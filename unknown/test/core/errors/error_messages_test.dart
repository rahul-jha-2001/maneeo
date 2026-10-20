import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/l10n/app_localizations_en.dart';

void main() {
  final l10n = AppLocalizationsEn();

  test('maps a known code to the localized message, not the server text', () {
    const error = VersionConflictException('row 17 version mismatch');
    final message = userMessageFor(l10n, error);
    expect(message, l10n.errVersionConflict);
    expect(message, isNot(contains('row 17')));
  });

  test('network and server failures tell the user what to do', () {
    expect(
      userMessageFor(l10n, const NetworkUnavailableException()),
      l10n.errNetworkUnavailable,
    );
    expect(
      userMessageFor(l10n, const ServerUnavailableException()),
      l10n.errServerUnavailable,
    );
  });

  test('keeps server detail for validation errors', () {
    const error = ValidationException('Price must be greater than zero.');
    expect(userMessageFor(l10n, error), 'Price must be greater than zero.');
  });

  test('an unmapped code with no message falls back to a generic message', () {
    const error = ConflictException('', 'some_new_code');
    expect(userMessageFor(l10n, error), l10n.errUnknown);
  });

  test('every mapped code resolves to a non-empty message', () {
    final errors = <AppException>[
      const AuthRequiredException(),
      const StoreAccessDeniedException(),
      const PermissionDeniedException(),
      const InvalidJoinCodeException(),
      const EmptyBillException(),
      const DuplicateBarcodeException(),
      const ProductNotDeletableException(),
      const DraftOwnedByAnotherDeviceException(),
    ];
    for (final error in errors) {
      expect(userMessageFor(l10n, error), isNotEmpty, reason: error.code);
      expect(userMessageFor(l10n, error), isNot(error.message));
    }
  });

  test('userMessageForError never exposes raw non-app exception text', () {
    expect(
      userMessageForError(l10n, StateError('boom: secret internals')),
      l10n.errUnknown,
    );
    expect(
      userMessageForError(l10n, const NetworkUnavailableException()),
      l10n.errNetworkUnavailable,
    );
  });
}
