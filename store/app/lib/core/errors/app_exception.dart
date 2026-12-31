sealed class AppException implements Exception {
  const AppException(this.message, {this.code, this.details});

  final String message;
  final String? code;
  final Map<String, dynamic>? details;

  @override
  String toString() =>
      '$runtimeType: $message${code != null ? ' (code: $code)' : ''}';
}

final class ValidationException extends AppException {
  const ValidationException(
    super.message, {
    super.code = 'validation_error',
    super.details,
    String? field,
    // ignore: prefer_initializing_formals
  }) : _field = field;

  final String? _field;

  String? get field => _field ?? details?['field'] as String?;
}

final class NotFoundException extends AppException {
  const NotFoundException(
    super.message, {
    super.code = 'not_found',
    super.details,
  });
}

/// Stock shortage for one product, aggregated across every bill line that
/// sells it. Quantities are integer base units.
final class StockShortage {
  const StockShortage({
    required this.productId,
    required this.availableBaseQuantity,
    required this.requiredBaseQuantity,
  });

  final String productId;
  final int availableBaseQuantity;
  final int requiredBaseQuantity;

  /// Parses backend `insufficient_stock.details`; returns null when any field
  /// is missing or malformed so callers never invent zero quantities.
  static StockShortage? tryParse(Map<String, dynamic>? details) {
    if (details == null) return null;
    final productId = details['product_id'];
    final available = details['available'];
    final required = details['required'];
    if (productId is! String || productId.isEmpty) return null;
    // Stock may be below zero when the store sells past its count.
    if (available is! int) return null;
    if (required is! int || required <= 0) return null;
    return StockShortage(
      productId: productId,
      availableBaseQuantity: available,
      requiredBaseQuantity: required,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StockShortage &&
      other.productId == productId &&
      other.availableBaseQuantity == availableBaseQuantity &&
      other.requiredBaseQuantity == requiredBaseQuantity;

  @override
  int get hashCode =>
      Object.hash(productId, availableBaseQuantity, requiredBaseQuantity);
}

final class InsufficientStockException extends AppException {
  const InsufficientStockException(
    super.message, {
    required this.shortage,
    super.code = 'insufficient_stock',
    super.details,
  });

  final StockShortage shortage;
}

final class AuthRequiredException extends AppException {
  const AuthRequiredException([
    super.message = 'Authentication is required. Please sign in.',
    String? code,
  ]) : super(code: code ?? 'authentication_required');
}

final class InitialStoreRequiredException extends AppException {
  const InitialStoreRequiredException([
    super.message = 'store_name is required for initial store creation',
  ]) : super(code: 'initial_store_required');
}

final class StoreAccessDeniedException extends AppException {
  const StoreAccessDeniedException([
    super.message = 'You do not have access to this store.',
  ]) : super(code: 'forbidden');
}

final class PermissionDeniedException extends AppException {
  const PermissionDeniedException([
    super.message = 'You do not have permission to perform this action.',
  ]) : super(code: 'permission_denied');
}

final class InvalidJoinCodeException extends AppException {
  const InvalidJoinCodeException([
    super.message = 'No store matches this join code.',
  ]) : super(code: 'invalid_join_code');
}

final class AlreadyStoreMemberException extends AppException {
  const AlreadyStoreMemberException([
    super.message = 'You are already a member of this store.',
  ]) : super(code: 'already_store_member');
}

final class AccessRequestPendingException extends AppException {
  const AccessRequestPendingException([
    super.message = 'A join request is already pending for this store.',
  ]) : super(code: 'access_request_pending');
}

final class AccessRequestDecidedException extends AppException {
  const AccessRequestDecidedException([
    super.message =
        'This access request has already been approved or rejected.',
  ]) : super(code: 'access_request_decided');
}

final class OwnerMembershipImmutableException extends AppException {
  const OwnerMembershipImmutableException([
    super.message = 'Store owner membership cannot be modified or suspended.',
  ]) : super(code: 'owner_membership_immutable');
}

final class DisplayNameRequiredException extends AppException {
  const DisplayNameRequiredException([
    super.message = 'Display name is required to complete profile setup.',
  ]) : super(code: 'display_name_required');
}

final class RoleRequiredException extends AppException {
  const RoleRequiredException([
    super.message = 'At least one role is required.',
  ]) : super(code: 'role_required');
}

final class InvalidRoleException extends AppException {
  const InvalidRoleException([super.message = 'Selected role is invalid.'])
    : super(code: 'invalid_role');
}

final class PhoneNumberConflictException extends AppException {
  const PhoneNumberConflictException([
    super.message = 'This phone number is associated with another account.',
  ]) : super(code: 'phone_number_conflict');
}

final class VersionConflictException extends AppException {
  const VersionConflictException([
    super.message =
        'The record was modified elsewhere. Please refresh and try again.',
  ]) : super(code: 'version_conflict');
}

final class IdempotencyConflictException extends AppException {
  const IdempotencyConflictException([
    super.message = 'A conflicting request with the same idempotency key is processing or completed.',
  ]) : super(code: 'idempotency_conflict');
}

final class NetworkUnavailableException extends AppException {
  const NetworkUnavailableException([
    super.message =
        'Cannot connect to backend server. Please check your network.',
  ]) : super(code: 'network_unavailable');
}

final class ServerUnavailableException extends AppException {
  const ServerUnavailableException([
    super.message = 'Server is currently unavailable. Please try again later.',
  ]) : super(code: 'server_unavailable');
}

final class UnexpectedServerException extends AppException {
  const UnexpectedServerException([
    super.message = 'An unexpected server error occurred.',
    String? code,
    Map<String, dynamic>? details,
  ]) : super(code: code ?? 'internal_server_error', details: details);
}

final class ConflictException extends AppException {
  const ConflictException([
    super.message = 'A conflict occurred.',
    String? code,
    Map<String, dynamic>? details,
  ]) : super(code: code ?? 'conflict', details: details);
}

final class EmptyBillException extends AppException {
  const EmptyBillException([
    super.message = 'Cannot checkout an empty bill.',
    Map<String, dynamic>? details,
  ]) : super(code: 'empty_bill', details: details);
}

final class CashReceivedTooLowException extends AppException {
  const CashReceivedTooLowException([
    super.message = 'Amount tendered is less than total due.',
    Map<String, dynamic>? details,
  ]) : super(code: 'cash_received_too_low', details: details);
}

final class UpiNotConfiguredException extends AppException {
  const UpiNotConfiguredException([
    super.message = 'Store UPI is not configured.',
    Map<String, dynamic>? details,
  ]) : super(code: 'upi_not_configured', details: details);
}

final class BillNotDraftException extends AppException {
  const BillNotDraftException([
    super.message = 'Bill is not in draft status.',
    Map<String, dynamic>? details,
  ]) : super(code: 'bill_not_draft', details: details);
}

final class CustomerPhoneConflictException extends AppException {
  const CustomerPhoneConflictException([
    super.message = 'Customer phone number conflicts with existing record.',
    Map<String, dynamic>? details,
  ]) : super(code: 'customer_phone_conflict', details: details);
}

final class InvalidCreditDueDateException extends AppException {
  const InvalidCreditDueDateException([
    super.message = 'Credit due date cannot be in the past.',
    Map<String, dynamic>? details,
  ]) : super(code: 'invalid_credit_due_date', details: details);
}

final class InvalidCheckoutException extends AppException {
  const InvalidCheckoutException([
    super.message = 'Invalid checkout request.',
    Map<String, dynamic>? details,
  ]) : super(code: 'invalid_checkout', details: details);
}

final class CustomerNotFoundException extends AppException {
  const CustomerNotFoundException([
    super.message = 'Customer not found.',
    Map<String, dynamic>? details,
  ]) : super(code: 'customer_not_found', details: details);
}

final class InvalidFixedQuantityException extends AppException {
  const InvalidFixedQuantityException([
    super.message = 'This option is sold in whole packs.',
    Map<String, dynamic>? details,
  ]) : super(code: 'invalid_fixed_quantity', details: details);
}

final class ProductInactiveException extends AppException {
  const ProductInactiveException([
    super.message = 'This product is inactive.',
    Map<String, dynamic>? details,
  ]) : super(code: 'product_inactive', details: details);
}

final class SellingOptionInactiveException extends AppException {
  const SellingOptionInactiveException([
    super.message = 'Selling option is inactive.',
    Map<String, dynamic>? details,
  ]) : super(code: 'selling_option_inactive', details: details);
}

final class InvalidStockReceiptException extends AppException {
  const InvalidStockReceiptException([
    super.message = 'Invalid stock receipt input.',
    Map<String, dynamic>? details,
  ]) : super(code: 'invalid_stock_receipt', details: details);
}

final class DuplicateBarcodeException extends AppException {
  const DuplicateBarcodeException([
    super.message = 'Barcode already assigned.',
    Map<String, dynamic>? details,
  ]) : super(code: 'duplicate_barcode', details: details);
}

final class BaseUnitLockedException extends AppException {
  const BaseUnitLockedException([
    super.message = 'Base unit cannot be changed once transactions exist.',
    Map<String, dynamic>? details,
  ]) : super(code: 'base_unit_locked', details: details);
}

final class ProductNotDeletableException extends AppException {
  const ProductNotDeletableException([
    super.message = 'This product cannot be deleted because it has history. Deactivate it instead.',
    this.reasons = const [],
    Map<String, dynamic>? details,
  ]) : super(code: 'product_not_deletable', details: details);

  final List<String> reasons;
}

/// Checkout was refused because the active draft still has unsynchronized local
/// work (pending/blocked operations, no server number, or a failed preflight
/// sync). The cashier must reconnect and retry.
final class DraftNotSynchronizedException extends AppException {
  const DraftNotSynchronizedException([
    super.message = 'Connect to sync this bill before payment',
    Map<String, dynamic>? details,
  ]) : super(code: 'draft_not_synchronized', details: details);
}

/// Compatibility mapping for responses from servers that still enforce the
/// former installation-based draft authorization rule.
final class DraftOwnedByAnotherDeviceException extends AppException {
  const DraftOwnedByAnotherDeviceException([
    super.message =
        'Another device owns this draft. Take ownership before payment.',
    Map<String, dynamic>? details,
  ]) : super(code: 'draft_owned_by_another_device', details: details);
}

/// The signed-in user did not create this draft and cannot change it.
final class DraftOwnedByAnotherUserException extends AppException {
  const DraftOwnedByAnotherUserException([
    super.message = 'Another user owns this draft.',
    Map<String, dynamic>? details,
  ]) : super(code: 'draft_owned_by_another_user', details: details);
}

/// Raised when the caller is the only owner of a shop that still has other
/// staff. Deleting the account would leave those staff with a shop nobody can
/// administer, so ownership has to be transferred or the staff removed first.
final class SoleStoreOwnerCannotDeleteAccountException extends AppException {
  const SoleStoreOwnerCannotDeleteAccountException([
    super.message =
        'You are the only owner of a shop that still has other staff.',
    this.storeNames = const [],
    Map<String, dynamic>? details,
  ]) : super(code: 'sole_store_owner_cannot_delete_account', details: details);

  /// Names of the shops blocking the deletion, when the server sent them.
  final List<String> storeNames;
}
