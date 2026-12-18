import 'dart:io' show Platform;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../logic/ocr_candidates.dart';

/// ML Kit works on Android and iOS (not on Windows or other desktop builds).
final bool ocrAvailable = Platform.isAndroid || Platform.isIOS;

/// Every recognised line in the photo with its height, read fully on the phone (offline).
Future<List<OcrLine>> readTextLines(String imagePath) async {
  if (!ocrAvailable) return const [];
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(imagePath));
    return [
      for (final block in result.blocks)
        for (final line in block.lines) OcrLine(line.text, line.boundingBox.height),
    ];
  } finally {
    await recognizer.close();
  }
}
