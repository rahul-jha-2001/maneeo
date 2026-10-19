/// A camera problem that the billing workspace can present to a cashier.
///
/// [debugCause] is retained for diagnostics only; it must never be rendered.
enum CameraFailureKind { permissionDenied, restartFailed, unavailable }

final class CameraFailure {
  const CameraFailure(this.kind, {this.debugCause});

  final CameraFailureKind kind;
  final Object? debugCause;

  String get title => switch (kind) {
    CameraFailureKind.permissionDenied => 'Camera permission is off',
    CameraFailureKind.restartFailed => 'Camera did not restart',
    CameraFailureKind.unavailable => 'Camera is unavailable',
  };

  String get message => switch (kind) {
    CameraFailureKind.permissionDenied =>
      'Allow camera access in Settings to scan barcodes.',
    CameraFailureKind.restartFailed =>
      'Close other apps using the camera, then try again.',
    CameraFailureKind.unavailable =>
      'Check that the camera is not in use, then try again.',
  };

  String get actionLabel => switch (kind) {
    CameraFailureKind.permissionDenied => 'Open settings',
    CameraFailureKind.restartFailed => 'Try again',
    CameraFailureKind.unavailable => 'Try again',
  };

  bool get opensSettings => kind == CameraFailureKind.permissionDenied;
}
