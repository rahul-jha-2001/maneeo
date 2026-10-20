import 'package:unknown/l10n/app_localizations.dart';

/// A camera problem that the billing workspace can present to a cashier.
///
/// [debugCause] is retained for diagnostics only; it must never be rendered.
enum CameraFailureKind { permissionDenied, restartFailed, unavailable }

final class CameraFailure {
  const CameraFailure(this.kind, {this.debugCause});

  final CameraFailureKind kind;
  final Object? debugCause;

  String title(AppLocalizations l10n) => switch (kind) {
    CameraFailureKind.permissionDenied => l10n.scannerFailurePermissionTitle,
    CameraFailureKind.restartFailed => l10n.scannerFailureRestartTitle,
    CameraFailureKind.unavailable => l10n.scannerFailureUnavailableTitle,
  };

  String message(AppLocalizations l10n) => switch (kind) {
    CameraFailureKind.permissionDenied => l10n.scannerFailurePermissionMessage,
    CameraFailureKind.restartFailed => l10n.scannerFailureRestartMessage,
    CameraFailureKind.unavailable => l10n.scannerFailureUnavailableMessage,
  };

  String actionLabel(AppLocalizations l10n) => switch (kind) {
    CameraFailureKind.permissionDenied => l10n.scannerFailurePermissionAction,
    CameraFailureKind.restartFailed => l10n.scannerTryAgain,
    CameraFailureKind.unavailable => l10n.scannerTryAgain,
  };

  bool get opensSettings => kind == CameraFailureKind.permissionDenied;
}
