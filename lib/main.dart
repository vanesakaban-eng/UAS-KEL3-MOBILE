import 'package:flutter/material.dart';
import 'package:uku_app/data/notification_service.dart';
import 'package:uku_app/features/auth/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Inisialisasi service notifikasi push perangkat lokal
  await NotificationService.instance.init();
  runApp(const UKuApp());
}

class UKuApp extends StatelessWidget {
  const UKuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'UKu',
      theme: ThemeData(
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: Colors.white,
      ),
      home: const SplashScreen(),
    );
  }
}
