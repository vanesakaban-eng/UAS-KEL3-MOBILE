import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class MobileApiException implements Exception {
  const MobileApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => message;
}

/// Hasil permintaan kode OTP. `demoCode` terisi ketika backend berjalan dalam
/// mode demo (kode tidak dikirim lewat email, melainkan ditampilkan di app).
class OtpDelivery {
  const OtpDelivery({required this.message, this.demoCode});

  final String message;
  final String? demoCode;

  bool get hasDemoCode => demoCode != null && demoCode!.isNotEmpty;
}

class MobileApi {
  MobileApi({
    http.Client? client,
    FlutterSecureStorage storage = const FlutterSecureStorage(),
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        _storage = storage,
        _baseUrls = baseUrl != null
            ? <String>[_normalizeBaseUrl(baseUrl)]
            : _candidateBaseUrls;

  static final shared = MobileApi();
  static const _tokenKey = 'auth.jwt';

  final http.Client _client;
  final FlutterSecureStorage _storage;
  final List<String> _baseUrls;

  static String _normalizeBaseUrl(String url) =>
      url.replaceFirst(RegExp(r'/$'), '');

  static List<String> get _candidateBaseUrls {
    final urls = <String>[];
    void add(String url) {
      final normalized = _normalizeBaseUrl(url);
      if (normalized.isNotEmpty && !urls.contains(normalized)) {
        urls.add(normalized);
      }
    }

    const configured = String.fromEnvironment('API_BASE_URL');
    if (configured.isNotEmpty) add(configured);
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Berguna saat backend dijangkau lewat USB (`adb reverse tcp:5001 tcp:5001`).
      add('http://127.0.0.1:5001/api');
      add('http://10.0.2.2:5001/api');
    } else {
      add('http://localhost:5001/api');
    }
    // Cadangan terakhir: backend produksi di Vercel, supaya aplikasi tetap
    // berfungsi di HP fisik tanpa harus satu Wi-Fi dengan laptop.
    add('https://backend-uku.vercel.app/api');
    return urls;
  }

  Future<String?> get token => _storage.read(key: _tokenKey);

  Future<bool> get hasToken async => (await token)?.isNotEmpty ?? false;

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) headers['Content-Type'] = 'application/json';
    if (authenticated) {
      final savedToken = await token;
      if (savedToken != null) headers['Authorization'] = 'Bearer $savedToken';
    }

    MobileApiException? lastConnectionError;
    for (final baseUrl in _baseUrls) {
      final request = http.Request(method, Uri.parse('$baseUrl$path'))
        ..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      final streamedResponse = await _sendOnce(request);
      if (streamedResponse == null) {
        lastConnectionError = const MobileApiException(
          'Tidak dapat terhubung ke server. Periksa koneksi internet atau jaringan.',
        );
        continue;
      }
      final response = await http.Response.fromStream(streamedResponse);
      final decoded =
          response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const MobileApiException('Format respons server tidak valid.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw MobileApiException(
          decoded['message']?.toString() ?? 'Permintaan ke server gagal.',
          statusCode: response.statusCode,
          code: decoded['code']?.toString(),
        );
      }
      return decoded;
    }

    throw lastConnectionError ??
        const MobileApiException('Tidak dapat terhubung ke server.');
  }

  Future<http.StreamedResponse?> _sendOnce(http.Request request) async {
    try {
      return await _client.send(request);
    } on http.ClientException {
      return null;
    }
  }

  Future<Map<String, dynamic>> _authenticate(
    String path,
    Map<String, Object?> body,
  ) async {
    final response = await _send(
      'POST',
      path,
      body: body,
      authenticated: false,
    );
    final value = response['token'];
    if (value is! String || value.isEmpty) {
      throw const MobileApiException('Server tidak mengembalikan token login.');
    }
    await _storage.write(key: _tokenKey, value: value);
    final user = response['user'];
    if (user is! Map<String, dynamic>) {
      throw const MobileApiException('Data pengguna dari server tidak valid.');
    }
    return user;
  }

  Future<Map<String, dynamic>> login(String email, String password) =>
      _authenticate('/auth/login-mobile', {'email': email, 'password': password});

  Future<String> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await _send(
      'POST',
      '/auth/register-mobile',
      authenticated: false,
      body: {
        'name': name,
        'email': email,
        'password': password,
      },
    );
    return result['message']?.toString() ?? 'Registrasi berhasil. Silakan login.';
  }

  Future<OtpDelivery> requestPasswordReset(String email) async {
    final result = await _send(
      'POST',
      '/auth/forgot-password',
      body: {'email': email},
      authenticated: false,
    );
    return OtpDelivery(
      message: result['message']?.toString() ?? 'Permintaan reset diproses.',
      demoCode: result['demoCode']?.toString(),
    );
  }

  Future<String> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final result = await _send(
      'POST',
      '/auth/reset-password',
      body: {'email': email, 'code': code, 'newPassword': newPassword},
      authenticated: false,
    );
    return result['message']?.toString() ?? 'Password berhasil diperbarui.';
  }

  Future<void> logout() async {
    try {
      await _send('POST', '/auth/logout');
    } catch (_) {
    } finally {
      await _storage.delete(key: _tokenKey);
    }
  }

  Future<Map<String, dynamic>> profile() async =>
      (await _send('GET', '/profile'))['user'] as Map<String, dynamic>;

  Future<void> updateProfile({
    required String name,
    required String email,
    required String username,
    required String phoneNumber,
    String? password,
  }) async {
    await _send('PUT', '/profile', body: {
      'name': name,
      'email': email,
      'username': username,
      'phoneNumber': phoneNumber,
      if (password != null && password.isNotEmpty) 'password': password,
    });
  }

  Future<Map<String, dynamic>> dashboard({String? month}) async =>
      _send('GET', '/dashboard${month == null ? '' : '?month=$month'}');

  Future<List<Map<String, dynamic>>> transactions({String? month}) async {
    final result = await _send(
      'GET',
      '/transactions${month == null ? '' : '?month=$month'}',
    );
    return (result['transactions'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> savings() async {
    final result = await _send('GET', '/savings');
    return (result['savings'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  /// Mengambil kategori dari sumber yang sama dengan halaman admin web
  /// (`GET /api/categories/web`), sehingga tambah/ubah kategori di web
  /// langsung tampil di mobile.
  Future<List<Map<String, dynamic>>> categories({
    String type = 'expense',
  }) async {
    final result = await _send(
      'GET',
      '/categories/web?type=${Uri.encodeQueryComponent(type)}',
    );
    final data = result['data'];
    if (data is! List) return const <Map<String, dynamic>>[];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  /// Menambah kategori ke tabel yang sama dengan web
  /// (`POST /api/categories/web`), sehingga kategori baru dari mobile
  /// ikut muncul di halaman kategori web.
  Future<Map<String, dynamic>> createCategory({
    required String name,
    String type = 'expense',
    String icon = 'utensils',
  }) async {
    final result = await _send('POST', '/categories/web', body: {
      'name': name,
      'type': type,
      'icon': icon,
    });
    final data = result['data'];
    return data is Map<String, dynamic> ? data : <String, dynamic>{};
  }

  Future<void> saveBudget(double amount, String month) async {
    await _send('PUT', '/budget', body: {'amount': amount, 'month': month});
  }

  Future<void> createTransaction({
    required String type,
    required String category,
    required double amount,
    required String date,
    required String location,
    required String purpose,
    required String method,
  }) async {
    await _send('POST', '/transactions', body: {
      'type': type,
      'category': category,
      'amount': amount,
      'date': date,
      'location': location,
      'purpose': purpose,
      'method': method,
    });
  }

  Future<int> createSaving({
    required String name,
    required double target,
    required String note,
    required String category,
  }) async {
    final result = await _send('POST', '/savings', body: {
      'name': name,
      'target': target,
      'note': note,
      'category': category,
    });
    return (result['id'] as num).toInt();
  }

  Future<void> addSavingDeposit({
    required int savingId,
    required double amount,
  }) async {
    await _send('POST', '/savings/$savingId/deposits',
        body: {'amount': amount});
  }

  /// Memanggil Endpoint AI Backend (Gemini / AI Module)
  /// dengan Role, Constraint, dan Output Schema yang divalidasi JSON.
  ///
  /// Respons backend berbentuk `{ data: { id, data: {...}, verificationStatus } }`,
  /// jadi keluaran AI yang sebenarnya diambil dari `data.data`.
  Future<Map<String, dynamic>> sendAiAnalysis({
    required String input,
    String promptType = 'financial_insight',
  }) async {
    final result = await _send('POST', '/ai/analyze', body: {
      'input': input,
      'promptType': promptType,
    });
    final wrapper = result['data'];
    if (wrapper is Map<String, dynamic>) {
      final output = wrapper['data'];
      if (output is Map<String, dynamic>) {
        return <String, dynamic>{
          ...output,
          'verificationStatus': wrapper['verificationStatus'] ?? 'pending',
        };
      }
      return wrapper;
    }
    return result;
  }

  /// Mengambil riwayat insight AI pengguna
  Future<List<Map<String, dynamic>>> getAiHistory() async {
    final result = await _send('GET', '/ai/history');
    return (result['data'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
  }
}