import 'dart:typed_data';

/// Turns a photo into the same embedding the backend computes for
/// [modelId], so on-device matching can compare against stored vectors.
abstract interface class ImageEmbedder {
  String get modelId;

  /// Loads the model and primes it with one dummy inference so the first real
  /// [embed] is fast. MUST NOT throw: failures are swallowed (a later [embed]
  /// reports its own error). Idempotent, and safe to call repeatedly and
  /// concurrently.
  Future<void> warmUp();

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
