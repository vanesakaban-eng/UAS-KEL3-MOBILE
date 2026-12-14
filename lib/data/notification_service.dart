import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  int _notificationId = 0;

  /// ID unik berurutan supaya notifikasi baru tidak menimpa notifikasi lain
  /// yang muncul pada detik yang sama.
  int nextId() {
    _notificationId = (_notificationId + 1) % 1000000;
    return _notificationId;
  }

  Future<void> init() async {
    if (_isInitialized) return;

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    try {
      await _notificationsPlugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          debugPrint('Notification clicked: ${response.payload}');
        },
      );

      // Request notification permission for Android 13+
      final androidPlatform = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlatform != null) {
        await androidPlatform.requestNotificationsPermission();
      }

      _isInitialized = true;
      debugPrint('[NotificationService] Inisialisasi notifikasi berhasil.');
    } catch (e) {
      debugPrint('[NotificationService Warning] Gagal inisialisasi: $e');
    }
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'uku_mobile_channel',
        'UKu Financial Notifications',
        channelDescription: 'Notifikasi update finansial dan insight AI UKu',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
      );
      const iosDetails = DarwinNotificationDetails();
      const notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _notificationsPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: payload,
      );
    } catch (e) {
      debugPrint('[NotificationService] Gagal memunculkan notifikasi: $e');
    }
  }

  /// Push Notifikasi saat AI Insight selesai dianalisis
  Future<void> showAiInsightNotification(String category, String summary) async {
    await showNotification(
      id: nextId(),
      title: '✨ Insight AI Finansial Baru ($category)',
      body: summary.length > 80 ? '${summary.substring(0, 77)}...' : summary,
      payload: 'ai_insight',
    );
  }

  /// Push Notifikasi saat pengeluaran baru dicatat
  Future<void> showExpenseNotification(String title, double amount) async {
    await showNotification(
      id: nextId(),
      title: '📝 Pengeluaran Berhasil Dicatat',
      body: '$title sebesar Rp ${amount.toStringAsFixed(0)} telah ditambahkan ke pembukuan.',
      payload: 'expense_added',
    );
  }

  /// Push Notifikasi peringatan saat sisa budget mendekati batas
  Future<void> showBudgetWarningNotification(double remaining) async {
    await showNotification(
      id: nextId(),
      title: '⚠️ Peringatan Anggaran UKu',
      body: 'Sisa budget Anda saat ini tinggal Rp ${remaining.toStringAsFixed(0)}. Perhatikan pengeluaran non-esensial!',
      payload: 'budget_warning',
    );
  }

  /// Push Notifikasi saat setoran tabungan berhasil dicatat.
  Future<void> showSavingDepositNotification({
    required String name,
    required double amount,
    required double current,
    required double target,
  }) async {
    final reached = target > 0 && current >= target;
    final String body;
    if (reached) {
      body = 'Selamat! Target "$name" sudah tercapai. '
          'Total tabungan ${_rupiah(current)}.';
    } else {
      final percent = target > 0
          ? (current / target * 100).clamp(0, 100).toStringAsFixed(0)
          : '0';
      final remaining = target > 0 ? target - current : 0;
      body = 'Setoran ${_rupiah(amount)} untuk "$name" berhasil. '
          'Progres $percent%'
          '${target > 0 ? ', sisa ${_rupiah(remaining)} lagi.' : '.'}';
    }
    await showNotification(
      id: nextId(),
      title: reached
          ? '🎉 Target Tabungan Tercapai'
          : '💰 Setoran Tabungan Berhasil',
      body: body,
      payload: 'saving_deposit',
    );
  }

  /// Push Notifikasi saat target tabungan baru dibuat.
  Future<void> showSavingCreatedNotification({
    required String name,
    required double target,
  }) async {
    await showNotification(
      id: nextId(),
      title: '🎯 Target Tabungan Dibuat',
      body: 'Target "$name" sebesar ${_rupiah(target)} siap diwujudkan. '
          'Mulai sisihkan sedikit demi sedikit!',
      payload: 'saving_created',
    );
  }
}

String _rupiah(num value) {
  final text = value.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write('.');
    buffer.write(text[i]);
  }
  return 'Rp ${buffer.toString()}';
}
