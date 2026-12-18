/// On-device text recognition. ML Kit runs on Android and iOS only, so the web build gets a stub.
library;

export 'ocr_stub.dart' if (dart.library.io) 'ocr_mlkit.dart';
