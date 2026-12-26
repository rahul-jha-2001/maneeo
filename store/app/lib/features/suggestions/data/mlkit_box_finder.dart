import 'dart:ui';

import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';

/// ML Kit's most prominent object in an image file, or null. Labels are ignored.
Future<Rect?> mlKitFindBox(String imagePath) async {
  final detector = ObjectDetector(
    options: ObjectDetectorOptions(
      mode: DetectionMode.single,
      classifyObjects: false,
      multipleObjects: false,
    ),
  );
  try {
    final objects = await detector.processImage(
      InputImage.fromFilePath(imagePath),
    );
    if (objects.isEmpty) return null;
    return objects.first.boundingBox;
  } finally {
    await detector.close();
  }
}
