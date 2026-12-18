import '../logic/ocr_candidates.dart';

/// Web: no on-device OCR. The screen offers AI reading and manual search instead.
const bool ocrAvailable = false;

Future<List<OcrLine>> readTextLines(String imagePath) async => const [];
