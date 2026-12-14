import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Hasil analisis AI dari backend (`POST /api/ai/analyze`).
class AiInsight {
  const AiInsight({
    required this.summary,
    required this.categorySuggestion,
    required this.totalAmount,
    required this.riskLevel,
    required this.insights,
    required this.actionableAdvice,
    this.verificationStatus = 'pending',
  });

  final String summary;
  final String categorySuggestion;
  final double totalAmount;
  final String riskLevel;
  final List<String> insights;
  final List<String> actionableAdvice;
  final String verificationStatus;

  factory AiInsight.fromJson(Map<String, dynamic> json) {
    final rawInsights = json['insights'];
    final rawAdvice = json['actionable_advice'];
    return AiInsight(
      summary: (json['summary'] as String?)?.trim() ?? '',
      categorySuggestion:
          (json['category_suggestion'] as String?)?.trim() ?? 'Lainnya',
      totalAmount:
          double.tryParse('${json['total_amount'] ?? 0}')?.toDouble() ?? 0,
      riskLevel: (json['risk_level'] as String?)?.toLowerCase() ?? 'low',
      insights: rawInsights is List
          ? rawInsights
              .map((item) => item.toString().trim())
              .where((item) => item.isNotEmpty)
              .toList()
          : const [],
      actionableAdvice: rawAdvice is List
          ? rawAdvice
              .map((item) => item.toString().trim())
              .where((item) => item.isNotEmpty)
              .toList()
          : const [],
      verificationStatus:
          (json['verificationStatus'] as String?)?.trim() ?? 'pending',
    );
  }

  Map<String, dynamic> toJson() => {
        'summary': summary,
        'category_suggestion': categorySuggestion,
        'total_amount': totalAmount,
        'risk_level': riskLevel,
        'insights': insights,
        'actionable_advice': actionableAdvice,
        'verificationStatus': verificationStatus,
      };

  String get riskLabel => switch (riskLevel) {
        'high' => 'Risiko tinggi',
        'medium' => 'Risiko sedang',
        _ => 'Risiko rendah',
      };
}

/// Cache lokal agar aplikasi tidak memanggil AI berulang kali untuk data
/// keuangan yang sama (mis. setiap kali beranda dibuka).
class AiInsightCache {
  AiInsightCache._();

  static const _key = 'ai.insight.cache';

  static Future<AiInsight?> read(String signature) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['signature'] != signature) return null;
      final output = decoded['output'];
      if (output is! Map<String, dynamic>) return null;
      return AiInsight.fromJson(output);
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String signature, AiInsight insight) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        _key,
        jsonEncode({'signature': signature, 'output': insight.toJson()}),
      );
    } catch (_) {
      // Cache bersifat opsional; abaikan jika penyimpanan tidak tersedia.
    }
  }
}

/// Menyusun ringkasan data keuangan yang dikirim ke backend sebagai input AI.
/// Ringkas dan deterministik supaya bisa dipakai sebagai kunci cache.
String buildFinancialPrompt({
  required bool hasBudget,
  required double budget,
  required double monthExpense,
  required double spentPercentage,
  required Map<String, double> categoryTotals,
}) {
  final buffer = StringBuffer()
    ..writeln('Data keuangan pengguna UKu bulan ini:')
    ..writeln('- Budget bulanan: ${hasBudget ? _formatRupiah(budget) : 'belum diatur'}')
    ..writeln('- Total pengeluaran: ${_formatRupiah(monthExpense)}')
    ..writeln(
      '- Sisa budget: ${hasBudget ? _formatRupiah(budget - monthExpense) : 'tidak tersedia'}',
    )
    ..writeln(
      '- Persentase budget terpakai: ${spentPercentage.toStringAsFixed(1)}%',
    );

  if (categoryTotals.isNotEmpty) {
    final entries = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    buffer.writeln('- Rincian pengeluaran per kategori:');
    for (final entry in entries) {
      buffer.writeln('  * ${entry.key}: ${_formatRupiah(entry.value)}');
    }
  }

  buffer.write(
    'Berikan analisis kondisi keuangan dan saran actionable untuk pengguna. '
    'Fokus pada pengeluaran yang tidak mendesak dan cara menjaga budget.',
  );
  return buffer.toString();
}

String _formatRupiah(num value) {
  final text = value.round().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write('.');
    buffer.write(text[i]);
  }
  return 'Rp $buffer';
}
