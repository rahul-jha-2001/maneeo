import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class ProductImageStore {
  ProductImageStore({
    Future<Directory> Function()? documentsDirectory,
    Uuid? uuid,
  }) : _documentsDirectory =
           documentsDirectory ?? getApplicationDocumentsDirectory,
       _uuid = uuid ?? const Uuid();

  final Future<Directory> Function() _documentsDirectory;
  final Uuid _uuid;

  Future<String> persistSelected(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException(
        'Selected product image does not exist',
        sourcePath,
      );
    }
    final documents = await _documentsDirectory();
    final imageDirectory = Directory('${documents.path}/product_images');
    await imageDirectory.create(recursive: true);
    final extension = _extensionOf(sourcePath);
    final destination = File('${imageDirectory.path}/${_uuid.v4()}$extension');
    await source.copy(destination.path);
    return destination.path;
  }
}

String _extensionOf(String path) {
  final slash = path.lastIndexOf(Platform.pathSeparator);
  final dot = path.lastIndexOf('.');
  if (dot <= slash || dot == path.length - 1) return '.jpg';
  final extension = path.substring(dot).toLowerCase();
  return extension.length <= 6 ? extension : '.jpg';
}
