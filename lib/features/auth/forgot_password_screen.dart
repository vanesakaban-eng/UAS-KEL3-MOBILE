import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uku_app/data/mobile_api.dart';
import 'package:uku_app/data/notification_service.dart';
import 'package:uku_app/widgets/app_back_button.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const _orange = Color(0xFFFAAE36);
  late final TextEditingController _emailController;
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _codeSent = false;
  bool _isLoading = false;
  String? _sentEmail;
  Timer? _resendTimer;
  int _resendSeconds = 0;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _sendCode({bool resend = false}) async {
    if (_isLoading) return;
    if (resend && _resendSeconds > 0) return;
    final email = _emailController.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      _showMessage('Masukkan alamat email yang valid.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final delivery = await MobileApi.shared.requestPasswordReset(email);
      if (!mounted) return;
      final demoCode = delivery.demoCode;
      if (demoCode != null && demoCode.isNotEmpty) {
        _codeController.text = demoCode;
      }
      setState(() {
        _codeSent = true;
        _sentEmail = email;
        _resendSeconds = 60;
      });
      _startResendCountdown();
      NotificationService.instance.showNotification(
        id: NotificationService.instance.nextId(),
        title: '📧 Cek Email Kamu',
        body: (demoCode != null && demoCode.isNotEmpty)
            ? 'Kode reset password UKu Anda: $demoCode'
            : 'Kode reset password dikirim ke $email. Buka Gmail untuk melihat kodenya.',
        payload: 'password_reset',
      );
      _showMessage((demoCode != null && demoCode.isNotEmpty)
          ? 'Kode demo terisi otomatis. Buat kata sandi baru kamu.'
          : 'Kode sudah dikirim ke email kamu. Cek inbox atau folder spam.');
    } catch (error) {
      _showMessage(error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  void _changeEmail() {
    _resendTimer?.cancel();
    setState(() {
      _codeSent = false;
      _sentEmail = null;
      _resendSeconds = 0;
      _codeController.clear();
      _passwordController.clear();
      _confirmController.clear();
    });
  }

  Future<void> _resetPassword() async {
    if (_isLoading) return;
    if (_codeController.text.trim().length != 6) {
      _showMessage('Masukkan kode 6 digit dari email.');
      return;
    }
    if (_passwordController.text.length < 8 ||
        _passwordController.text != _confirmController.text) {
      _showMessage('Password minimal 8 karakter dan harus sama.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final email = _sentEmail ?? _emailController.text.trim();
      final message = await MobileApi.shared.resetPassword(
        email: email,
        code: _codeController.text.trim(),
        newPassword: _passwordController.text,
      );
      if (!mounted) return;
      NotificationService.instance.showNotification(
        id: NotificationService.instance.nextId(),
        title: '🔐 Password Berhasil Diubah',
        body: 'Password akun $email sudah diperbarui. Silakan login kembali.',
        payload: 'password_changed',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      Navigator.pop(context, email);
    } catch (error) {
      _showMessage(error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _buildInputGroup(
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
    bool obscureText = false,
    bool enabled = true,
    List<TextInputFormatter>? inputFormatters,
    int? maxLength,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 34,
            child: TextField(
              controller: controller,
              enabled: enabled,
              obscureText: obscureText,
              keyboardType: keyboardType,
              inputFormatters: inputFormatters,
              maxLength: maxLength,
              style: const TextStyle(fontSize: 11),
              decoration: InputDecoration(
                hintText: 'type here',
                hintStyle: const TextStyle(
                  fontSize: 10,
                  color: Colors.black38,
                ),
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(7),
                  borderSide: const BorderSide(color: Colors.black26),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(7),
                  borderSide: const BorderSide(color: Colors.black26),
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(7),
                  borderSide: const BorderSide(color: Colors.black26),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(7),
                  borderSide: const BorderSide(color: _orange),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required VoidCallback? onPressed,
    required Color backgroundColor,
    Color foregroundColor = Colors.white,
  }) {
    return SizedBox(
      height: 36,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          disabledBackgroundColor: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
          ),
          elevation: backgroundColor == _orange ? 2 : 0,
        ),
        child: Text(label, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 90,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          top: 12,
                          child: Transform.translate(
                            offset: const Offset(-20, 0),
                            child: AppBackButton(
                              onPressed: () => Navigator.pop(context),
                            ),
                          ),
                        ),
                        const Align(
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: EdgeInsets.only(top: 58),
                            child: Text(
                              'Lupa Password',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildInputGroup(
                    'Email Akun',
                    _emailController,
                    keyboardType: TextInputType.emailAddress,
                    enabled: !_codeSent,
                  ),
                  if (_codeSent)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Kode 6 digit sudah dikirim ke ${_sentEmail ?? _emailController.text}. Buka Gmail (atau folder spam), lalu masukkan kodenya di bawah.',
                        style: const TextStyle(
                          fontSize: 10,
                          height: 1.4,
                          color: Colors.black54,
                        ),
                      ),
                    ),
                  if (!_codeSent) ...[
                    const SizedBox(height: 2),
                    _buildActionButton(
                      label: _isLoading ? 'Mengirim...' : 'Kirim Kode ke Email',
                      onPressed: _isLoading ? null : () => _sendCode(),
                      backgroundColor: _orange,
                    ),
                    const SizedBox(height: 10),
                    _buildActionButton(
                      label: 'Batalkan',
                      onPressed:
                          _isLoading ? null : () => Navigator.pop(context),
                      backgroundColor: const Color(0xFFD6D6D6),
                      foregroundColor: Colors.black,
                    ),
                  ],
                  if (_codeSent) ...[
                    _buildInputGroup(
                      'Kode 6 Digit',
                      _codeController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      maxLength: 6,
                    ),
                    _buildInputGroup(
                      'Password Baru',
                      _passwordController,
                      obscureText: true,
                    ),
                    _buildInputGroup(
                      'Konfirmasi Password Baru',
                      _confirmController,
                      obscureText: true,
                    ),
                    const SizedBox(height: 2),
                    _buildActionButton(
                      label:
                          _isLoading ? 'Menyimpan...' : 'Simpan Password Baru',
                      onPressed: _isLoading ? null : _resetPassword,
                      backgroundColor: _orange,
                    ),
                    const SizedBox(height: 10),
                    _buildActionButton(
                      label: 'Batalkan',
                      onPressed:
                          _isLoading ? null : () => Navigator.pop(context),
                      backgroundColor: const Color(0xFFD6D6D6),
                      foregroundColor: Colors.black,
                    ),
                    Center(
                      child: TextButton(
                        onPressed: (_isLoading || _resendSeconds > 0)
                            ? null
                            : () => _sendCode(resend: true),
                        style: TextButton.styleFrom(
                          foregroundColor: _orange,
                          disabledForegroundColor: Colors.black38,
                          textStyle: const TextStyle(fontSize: 12),
                        ),
                        child: Text(_resendSeconds > 0
                            ? 'Kirim ulang dalam ${_resendSeconds}s'
                            : 'Kirim ulang kode'),
                      ),
                    ),
                    TextButton(
                      onPressed: _isLoading ? null : _changeEmail,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.black54,
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      child: const Text('Gunakan email lain'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
