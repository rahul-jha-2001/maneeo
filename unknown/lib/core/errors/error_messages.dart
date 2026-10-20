import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/l10n/app_localizations.dart';

/// The localized, user-facing message for [error].
///
/// Maps the stable backend `code` to a translated message so users never see
/// English server text or exception details. Codes that carry specific
/// server detail (validation, conflicts, stock shortages) or are not mapped
/// keep the server's own message so no useful detail is lost.
String userMessageFor(AppLocalizations l10n, AppException error) {
  return switch (error.code) {
    'network_unavailable' => l10n.errNetworkUnavailable,
    'server_unavailable' => l10n.errServerUnavailable,
    'internal_server_error' => l10n.errUnexpectedServer,
    'authentication_required' => l10n.errAuthRequired,
    'forbidden' => l10n.errStoreAccessDenied,
    'permission_denied' => l10n.errPermissionDenied,
    'invalid_join_code' => l10n.errInvalidJoinCode,
    'already_store_member' => l10n.errAlreadyStoreMember,
    'access_request_pending' => l10n.errAccessRequestPending,
    'access_request_decided' => l10n.errAccessRequestDecided,
    'owner_membership_immutable' => l10n.errOwnerMembershipImmutable,
    'display_name_required' => l10n.errDisplayNameRequired,
    'role_required' => l10n.errRoleRequired,
    'invalid_role' => l10n.errInvalidRole,
    'phone_number_conflict' => l10n.errPhoneNumberConflict,
    'version_conflict' => l10n.errVersionConflict,
    'idempotency_conflict' => l10n.errIdempotencyConflict,
    'empty_bill' => l10n.errEmptyBill,
    'cash_received_too_low' => l10n.errCashTooLow,
    'upi_not_configured' => l10n.errUpiNotConfigured,
    'bill_not_draft' => l10n.errBillNotDraft,
    'customer_phone_conflict' => l10n.errCustomerPhoneConflict,
    'invalid_credit_due_date' => l10n.errInvalidCreditDueDate,
    'customer_not_found' => l10n.errCustomerNotFound,
    'invalid_fixed_quantity' => l10n.errInvalidFixedQuantity,
    'product_inactive' => l10n.errProductInactive,
    'selling_option_inactive' => l10n.errSellingOptionInactive,
    'duplicate_barcode' => l10n.errDuplicateBarcode,
    'base_unit_locked' => l10n.errBaseUnitLocked,
    'product_not_deletable' => l10n.errProductNotDeletable,
    'draft_not_synchronized' => l10n.errDraftNotSynchronized,
    'draft_owned_by_another_device' => l10n.errDraftOtherDevice,
    'draft_owned_by_another_user' => l10n.errDraftOtherUser,
    _ => error.message.isNotEmpty ? error.message : l10n.errUnknown,
  };
}

/// Like [userMessageFor] for any caught object: an [AppException] is mapped,
/// anything else shows the generic localized message so raw exception text
/// (stack-like English) never reaches the user.
String userMessageForError(AppLocalizations l10n, Object error) {
  return error is AppException ? userMessageFor(l10n, error) : l10n.errUnknown;
}
