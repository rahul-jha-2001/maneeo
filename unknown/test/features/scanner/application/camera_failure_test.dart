import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/application/camera_failure.dart';

void main() {
  test('uses the exact cashier title and action for permission denial', () {
    const failure = CameraFailure(CameraFailureKind.permissionDenied);

    expect(failure.title, 'Camera permission is off');
    expect(failure.actionLabel, 'Open settings');
    expect(failure.opensSettings, isTrue);
  });

  test('uses the exact cashier title and action for restart failure', () {
    const failure = CameraFailure(CameraFailureKind.restartFailed);

    expect(failure.title, 'Camera did not restart');
    expect(failure.actionLabel, 'Try again');
    expect(failure.opensSettings, isFalse);
  });

  test('uses the exact cashier title and action for an unavailable camera', () {
    const failure = CameraFailure(CameraFailureKind.unavailable);

    expect(failure.title, 'Camera is unavailable');
    expect(failure.actionLabel, 'Try again');
    expect(failure.opensSettings, isFalse);
  });

  test('keeps debugging causes out of every public string', () {
    final error = StateError('secret');

    for (final kind in CameraFailureKind.values) {
      final failure = CameraFailure(kind, debugCause: error);
      final publicCopy = [
        failure.title,
        failure.message,
        failure.actionLabel,
      ].join('\n');

      expect(publicCopy, isNot(contains('secret')));
      expect(publicCopy, isNot(contains('StateError')));
    }
  });

  test('gives every failure kind non-empty cashier guidance', () {
    for (final kind in CameraFailureKind.values) {
      final failure = CameraFailure(kind);

      expect(failure.title.trim(), isNotEmpty);
      expect(failure.message.trim(), isNotEmpty);
      expect(failure.actionLabel.trim(), isNotEmpty);
    }
  });
}
