import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class ReceiptOcr {
  static bool get isSupported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static Future<String> recognize(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(imagePath),
      );
      return result.text;
    } finally {
      await recognizer.close();
    }
  }

  /// Menyimpan teks OCR mentah (dan foto bill terakhir) supaya bisa ditarik
  /// dengan adb saat melakukan kalibrasi pola pembaca struk.
  ///
  /// Android 11+ memblokir `adb` membaca folder `Android/data`, jadi file
  /// ditulis ke `Android/media` milik aplikasi yang tetap bisa diakses.
  static Future<void> dumpDebug(
    String text, {
    List<int>? imageBytes,
  }) async {
    final candidates = <Directory>[
      Directory('/storage/emulated/0/Android/media/com.example.uku_app'),
      Directory('/sdcard/Android/media/com.example.uku_app'),
      Directory.systemTemp,
    ];
    for (final dir in candidates) {
      try {
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }
        await File('${dir.path}/uku_ocr_debug.txt').writeAsString(text);
        if (imageBytes != null && imageBytes.isNotEmpty) {
          await File('${dir.path}/uku_last_bill.jpg').writeAsBytes(imageBytes);
        }
        debugPrint('[ReceiptOCR] Debug disimpan di ${dir.path}');
        return;
      } catch (error) {
        debugPrint('[ReceiptOCR] Gagal menulis debug di ${dir.path}: $error');
      }
    }
  }
}
