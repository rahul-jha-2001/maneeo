import 'dart:typed_data';

/// Turns a photo into the same embedding the backend computes for
/// [modelId], so on-device matching can compare against stored vectors.
abstract interface class ImageEmbedder {
  String get modelId;

  /// Returns an L2-normalised vector of length 384.
  ///
  /// Never returns a placeholder vector: every failure is an exception (see
  /// the implementation for the exact types).
  Future<Float32List> embed(Uint8List jpeg);
}

/// The model cannot run here: the asset is not bundled or cannot be read, or
/// the ONNX runtime/session could not be created. Callers fall back to the
/// backend.
final class ModelUnavailableException implements Exception {
  const ModelUnavailableException(this.message);
  final String message;

  @override
  String toString() => 'ModelUnavailableException: $message';
}

/// The model loaded, but running it failed or produced an unusable vector
/// (wrong length, zero norm, non-finite values).
final class EmbeddingFailedException implements Exception {
  const EmbeddingFailedException(this.message);
  final String message;

  @override
  String toString() => 'EmbeddingFailedException: $message';
}
