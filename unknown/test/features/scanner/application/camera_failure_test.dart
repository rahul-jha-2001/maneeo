import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/application/camera_failure.dart';
import 'package:unknown/features/scanner/presentation/camera_disclosure_gate.dart';
import 'package:unknown/l10n/app_localizations_en.dart';

void main() {
  final l10n = AppLocalizationsEn();

  test('uses the exact cashier title and action for permission denial', () {
    const failure = CameraFailure(CameraFailureKind.permissionDenied);

    expect(failure.title(l10n), 'Camera permission is off');
    expect(failure.actionLabel(l10n), 'Open settings');
    expect(failure.opensSettings, isTrue);
  });

  test('uses the exact cashier title and action for restart failure', () {
    const failure = CameraFailure(CameraFailureKind.restartFailed);

    expect(failure.title(l10n), 'Camera did not restart');
    expect(failure.actionLabel(l10n), 'Try again');
    expect(failure.opensSettings, isFalse);
  });

  test('uses the exact cashier title and action for an unavailable camera', () {
    const failure = CameraFailure(CameraFailureKind.unavailable);

    expect(failure.title(l10n), 'Camera is unavailable');
    expect(failure.actionLabel(l10n), 'Try again');
    expect(failure.opensSettings, isFalse);
  });

  test('keeps debugging causes out of every public string', () {
    final error = StateError('secret');

    for (final kind in CameraFailureKind.values) {
      final failure = CameraFailure(kind, debugCause: error);
      final publicCopy = [
        failure.title(l10n),
        failure.message(l10n),
        failure.actionLabel(l10n),
      ].join('\n');

      expect(publicCopy, isNot(contains('secret')));
      expect(publicCopy, isNot(contains('StateError')));
    }
  });

  test('gives every failure kind non-empty cashier guidance', () {
    for (final kind in CameraFailureKind.values) {
      final failure = CameraFailure(kind);

      expect(failure.title(l10n).trim(), isNotEmpty);
      expect(failure.message(l10n).trim(), isNotEmpty);
      expect(failure.actionLabel(l10n).trim(), isNotEmpty);
    }
  });

  test('English disclosure copy matches the exported reference constant', () {
    expect(l10n.scannerDisclosureCopy, cameraDisclosureCopy);
  });
}
