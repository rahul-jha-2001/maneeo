import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Captures a product photo with the platform camera or gallery.
///
/// Throws when the source is unavailable (for example, camera permission
/// denied); the Photos section turns that into a gallery suggestion.
Future<Uint8List?> imagePickerPhotoCapture({required bool camera}) async {
  final file = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 2048,
  );
  return file?.readAsBytes();
}
