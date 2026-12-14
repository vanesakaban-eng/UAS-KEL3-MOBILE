import 'package:flutter/material.dart';
import 'package:uku_app/data/ai_insight.dart';
import 'package:uku_app/data/mobile_api.dart';
import 'package:uku_app/data/notification_service.dart';
import 'package:uku_app/data/uku_store.dart';
import 'package:uku_app/features/expense/recap_screen.dart';

/// Kartu insight AI di beranda.
///
/// Menampilkan insight lokal berbasis aturan terlebih dahulu agar UI tidak
/// kosong, lalu menggantinya dengan hasil AI backend (`/api/ai/analyze`) saat
/// tersedia. Hasil disimpan di cache lokal sehingga tidak memanggil AI berulang
/// kali untuk data keuangan yang sama.
class AiInsightCard extends StatefulWidget {
  const AiInsightCard({
    super.key,
    required this.store,
    required this.spentPercentage,
    this.onShowAnalysis,
  });

  final UkuStore store;
  final double spentPercentage;
  final VoidCallback? onShowAnalysis;

  @override
  State<AiInsightCard> createState() => _AiInsightCardState();
}

class _AiInsightCardState extends State<AiInsightCard> {
  AiInsight? _remote;
  bool _loading = false;
  bool _bootstrapping = false;
  String? _error;
  String _loadedSignature = '';
  String _lastNotified = '';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void didUpdateWidget(covariant AiInsightCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_prompt != _loadedSignature && !_loading) {
      _bootstrap();
    }
  }

  String get _prompt {
    final now = DateTime.now();
    final hasBudget = widget.store.hasBudgetForMonth(now) && widget.store.budget > 0;
    final monthExpense = widget.store
        .expensesForMonth(now)
        .fold<double>(0, (total, expense) => total + expense.amount);
    return buildFinancialPrompt(
      hasBudget: hasBudget,
      budget: widget.store.budget,
      monthExpense: monthExpense,
      spentPercentage: widget.spentPercentage,
      categoryTotals: widget.store.categoryTotals(now),
    );
  }

  Future<void> _bootstrap() async {
    if (_bootstrapping) return;
    _bootstrapping = true;
    try {
      final prompt = _prompt;
      final cached = await AiInsightCache.read(prompt);
      if (!mounted) return;
      if (cached != null) {
        _lastNotified = '${cached.categorySuggestion}|${cached.summary}';
        setState(() {
          _remote = cached;
          _loadedSignature = prompt;
        });
        return;
      }
      await _load(prompt);
    } finally {
      _bootstrapping = false;
    }
  }

  Future<void> _load(String prompt) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!await MobileApi.shared.hasToken) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _loadedSignature = prompt;
        });
        return;
      }
      final data = await MobileApi.shared.sendAiAnalysis(input: prompt);
      final insight = AiInsight.fromJson(data);
      await AiInsightCache.write(prompt, insight);
      if (!mounted) return;
      setState(() {
        _remote = insight;
        _loading = false;
        _loadedSignature = prompt;
      });
      _notify(insight);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Insight AI real-time belum tersedia, menampilkan analisis lokal.';
        _loadedSignature = prompt;
      });
    }
  }

  Future<void> _refresh() async {
    final prompt = _prompt;
    await _load(prompt);
  }

  void _notify(AiInsight insight) {
    final key = '${insight.categorySuggestion}|${insight.summary}';
    if (key == _lastNotified) return;
    _lastNotified = key;
    NotificationService.instance.showAiInsightNotification(
      insight.categorySuggestion,
      insight.summary,
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final hasBudget = widget.store.hasBudgetForMonth(now) && widget.store.budget > 0;
    final monthExpense = widget.store
        .expensesForMonth(now)
        .fold<double>(0, (total, expense) => total + expense.amount);
    final isOverBudget = hasBudget && monthExpense > widget.store.budget;
    final isNearBudget =
        hasBudget && widget.spentPercentage >= 80 && !isOverBudget;
    final statusColor = isOverBudget
        ? const Color(0xFFD84315)
        : isNearBudget
            ? const Color(0xFFE06B00)
            : const Color(0xFF2E7D32);
    final headline = !hasBudget
        ? 'Atur budget untuk memantau pengeluaranmu.'
        : isOverBudget
            ? 'Pengeluaranmu telah melewati batas!'
            : isNearBudget
                ? 'Pengeluaranmu hampir melewati batas!'
                : 'Pengeluaranmu masih dalam batas aman.';
    final localAnalysis = !hasBudget
        ? 'Total pengeluaranmu bulan ini ${rupiah(monthExpense)}. Atur budget bulanan agar AI Financial Assistant dapat membantu memantau kondisi keuanganmu.'
        : isOverBudget
            ? 'Pengeluaranmu sudah melebihi budget sebesar ${rupiah((monthExpense - widget.store.budget).toDouble())}. Tinjau kembali pengeluaran yang tidak mendesak agar kondisi keuangan tetap terkendali.'
            : isNearBudget
                ? 'Pengeluaranmu sudah mencapai ${widget.spentPercentage.toStringAsFixed(1)}% dari budget bulanan. Dengan sisa budget ${rupiah(widget.store.remainingBudget)}, sebaiknya kurangi pengeluaran yang tidak mendesak agar anggaranmu tetap terkendali.'
                : 'Pengeluaranmu baru mencapai ${widget.spentPercentage.toStringAsFixed(1)}% dari budget bulanan. Sisa budget ${rupiah(widget.store.remainingBudget)}; pertahankan kebiasaan belanja sesuai prioritas.';
    final localSuggestions = !hasBudget
        ? const [
            'Atur budget bulananmu.',
            'Catat pengeluaran secara rutin.',
            'Tinjau kembali pengeluaran tiap minggu.',
          ]
        : [
            'Prioritaskan kebutuhan utama.',
            isOverBudget || isNearBudget
                ? 'Kurangi pembelian yang tidak direncanakan.'
                : 'Sisihkan sisa budget untuk kebutuhan penting.',
            'Pantau pengeluaran harianmu.',
          ];
    final remote = _remote;
    final summaryText = remote?.summary.isNotEmpty == true
        ? remote!.summary
        : localAnalysis;
    final insightLines = remote?.insights ?? const <String>[];
    final suggestions =
        remote?.actionableAdvice.isNotEmpty == true
            ? remote!.actionableAdvice
            : localSuggestions;
    final riskColor = switch (remote?.riskLevel) {
      'high' => const Color(0xFFD84315),
      'medium' => const Color(0xFFE06B00),
      _ => const Color(0xFF2E7D32),
    };
    final analysisAction = widget.onShowAnalysis ??
        () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => RecapScreen(store: widget.store),
              ),
            );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'AI Financial Assistant',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.hourglass_top_rounded,
                    size: 18,
                    color: Colors.black38,
                  ),
                )
              else
                IconButton(
                  onPressed: _refresh,
                  tooltip: 'Perbarui insight AI',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _loading
                ? 'Menganalisis data keuangan dengan AI...'
                : remote != null
                    ? 'Insight AI real-time · ${remote.riskLabel}'
                    : 'Insight lokal (offline)',
            style: const TextStyle(color: Colors.black45, fontSize: 10),
          ),
          if (_error != null && remote == null) ...[
            const SizedBox(height: 4),
            Text(
              _error!,
              style: const TextStyle(color: Color(0xFFE06B00), fontSize: 10),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(
                hasBudget && !isOverBudget && !isNearBudget
                    ? Icons.check_circle_outline_rounded
                    : Icons.warning_amber_rounded,
                size: 20,
                color: statusColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  headline,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            rupiah(monthExpense),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Total pengeluaran bulan ini',
            style: TextStyle(color: Colors.black54, fontSize: 11),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: hasBudget ? (widget.spentPercentage / 100).clamp(0, 1) : 0,
              minHeight: 8,
              backgroundColor: const Color(0xFFEEEEEE),
              valueColor: AlwaysStoppedAnimation<Color>(statusColor),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Budget: ${hasBudget ? rupiah(widget.store.budget) : 'Belum diatur'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.black54, fontSize: 10),
                ),
              ),
              if (hasBudget) ...[
                const SizedBox(width: 8),
                Text(
                  '${widget.spentPercentage.toStringAsFixed(1)}% terpakai',
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFEEEEEE)),
          ),
          Row(
            children: [
              const Text(
                'Analisis AI',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              if (remote != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: riskColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    remote.riskLabel,
                    style: TextStyle(
                      color: riskColor,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            summaryText,
            style: const TextStyle(fontSize: 12, height: 1.5),
          ),
          if (insightLines.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final line in insightLines)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  ', style: TextStyle(fontSize: 12)),
                    Expanded(
                      child: Text(
                        line,
                        style: const TextStyle(fontSize: 12, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F3F3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.lightbulb_outline_rounded,
                        size: 17, color: Color(0xFFFF8A00)),
                    SizedBox(width: 7),
                    Text(
                      'Saran untukmu',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final suggestion in suggestions)
                  Padding(
                    padding: const EdgeInsets.only(left: 5, top: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('•  ', style: TextStyle(fontSize: 12)),
                        Expanded(
                          child: Text(
                            suggestion,
                            style: const TextStyle(fontSize: 12, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton(
              onPressed: analysisAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFAAE36),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: const Text(
                'Lihat Analisis Keuangan',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
