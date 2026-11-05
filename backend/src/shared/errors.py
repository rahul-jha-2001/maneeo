from typing import Any


class AppException(Exception):
    def __init__(
        self,
        code: str,
        message: str,
        status_code: int = 400,
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status_code = status_code
        self.details = details or {}


class NotFoundException(AppException):
    def __init__(
        self,
        message: str = "Resource not found",
        details: dict[str, Any] | None = None,
        code: str = "not_found",
    ) -> None:
        super().__init__(code=code, message=message, status_code=404, details=details)


class StoreNotFoundException(NotFoundException):
    def __init__(
        self,
        message: str = "Store not found",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="store_not_found", message=message, details=details)


class CustomerNotFoundException(NotFoundException):
    def __init__(
        self,
        message: str = "Customer not found",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="customer_not_found", message=message, details=details)


class UnauthorizedException(AppException):
    def __init__(
        self,
        message: str = "Unauthorized",
        details: dict[str, Any] | None = None,
        code: str = "unauthorized",
    ) -> None:
        super().__init__(code=code, message=message, status_code=401, details=details)


class AuthenticationRequiredException(UnauthorizedException):
    def __init__(
        self,
        message: str = "Authentication required",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="authentication_required", message=message, details=details)


class InvalidAuthTokenException(UnauthorizedException):
    def __init__(
        self,
        message: str = "Authentication token is invalid, expired, or revoked",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_auth_token", message=message, details=details)


class ForbiddenException(AppException):
    def __init__(
        self,
        message: str = "Forbidden",
        details: dict[str, Any] | None = None,
        code: str = "forbidden",
    ) -> None:
        super().__init__(code=code, message=message, status_code=403, details=details)


class UserDisabledException(ForbiddenException):
    def __init__(
        self,
        message: str = "User account is disabled",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="user_disabled", message=message, details=details)


class ConflictException(AppException):
    def __init__(
        self,
        code: str = "conflict",
        message: str = "Conflict",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code=code, message=message, status_code=409, details=details)


class SellingOptionInactiveException(ConflictException):
    def __init__(
        self,
        message: str = "Selling option is inactive",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="selling_option_inactive", message=message, details=details)


class ProductInactiveException(ConflictException):
    def __init__(
        self,
        message: str = "Product is inactive",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="product_inactive", message=message, details=details)


class VersionConflictException(ConflictException):
    def __init__(
        self,
        message: str = "Resource version conflict",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="version_conflict", message=message, details=details)


class IdempotencyConflictException(ConflictException):
    def __init__(
        self,
        message: str = "Idempotency key reused with different payload",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="idempotency_conflict", message=message, details=details)


class PhoneNumberConflictException(ConflictException):
    def __init__(
        self,
        message: str = "Verified phone number belongs to another internal user",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="phone_number_conflict", message=message, details=details)


class CustomerPhoneConflictException(ConflictException):
    def __init__(
        self,
        message: str = "Customer phone number conflict",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="customer_phone_conflict", message=message, details=details)


class InsufficientStockException(ConflictException):
    def __init__(
        self,
        message: str = "Insufficient stock",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="insufficient_stock", message=message, details=details)


class BillNotDraftException(ConflictException):
    def __init__(
        self,
        message: str = "Bill is not in draft status",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="bill_not_draft", message=message, details=details)


class ProductNotDeletableException(ConflictException):
    def __init__(
        self,
        message: str = (
            "This product cannot be deleted because it has history. Deactivate it instead."
        ),
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="product_not_deletable", message=message, details=details)


class EmptyBillException(AppException):
    def __init__(
        self,
        message: str = "Cannot checkout an empty bill",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="empty_bill", message=message, status_code=400, details=details)


class CashReceivedTooLowException(AppException):
    def __init__(
        self,
        message: str = "Amount tendered is less than bill total",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="cash_received_too_low",
            message=message,
            status_code=400,
            details=details,
        )


class UpiNotConfiguredException(AppException):
    def __init__(
        self,
        message: str = "Store UPI payment profile is not configured",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="upi_not_configured",
            message=message,
            status_code=400,
            details=details,
        )


class InvalidCheckoutException(AppException):
    def __init__(
        self,
        message: str = "Invalid checkout request",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_checkout", message=message, status_code=400, details=details)


class ValidationException(AppException):
    def __init__(
        self,
        message: str = "Validation failed",
        details: dict[str, Any] | None = None,
        code: str = "validation_error",
    ) -> None:
        super().__init__(code=code, message=message, status_code=422, details=details)


class InvalidCreditDueDateException(ValidationException):
    def __init__(
        self,
        message: str = "Credit due date cannot be in the past",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_credit_due_date", message=message, details=details)


class InvalidFixedQuantityException(ValidationException):
    def __init__(
        self,
        message: str = "This option is sold in whole packs",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_fixed_quantity", message=message, details=details)


class BaseUnitLockedException(ValidationException):
    def __init__(
        self,
        message: str = "Base unit cannot be changed once transactions exist",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="base_unit_locked", message=message, details=details)


class InitialStoreRequiredException(AppException):
    def __init__(
        self,
        message: str = "store_name is required for initial store creation",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="initial_store_required",
            message=message,
            status_code=422,
            details=details,
        )


class InvalidStoreContextException(AppException):
    def __init__(
        self,
        message: str = "Missing or malformed X-Store-ID header",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="invalid_store_context",
            message=message,
            status_code=400,
            details=details,
        )


class IdempotencyKeyRequiredException(AppException):
    def __init__(
        self,
        message: str = "Idempotency-Key header is required",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="idempotency_key_required", message=message, status_code=400, details=details
        )


class InvalidIdempotencyKeyException(AppException):
    def __init__(
        self,
        message: str = "Idempotency-Key header must be a valid UUID",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="invalid_idempotency_key", message=message, status_code=400, details=details
        )


class InvalidIfMatchException(AppException):
    def __init__(
        self,
        message: str = "If-Match header must be an integer version",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_if_match", message=message, status_code=400, details=details)


class PreconditionRequiredException(AppException):
    def __init__(
        self,
        message: str = "If-Match header is required for this operation",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="precondition_required", message=message, status_code=428, details=details
        )


class IdentityProviderUnavailableException(AppException):
    def __init__(
        self,
        message: str = "Identity provider is temporarily unavailable",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="identity_provider_unavailable", message=message, status_code=503, details=details
        )


class IdempotencyIncompleteException(AppException):
    def __init__(
        self,
        message: str = "A concurrent request with this Idempotency-Key did not complete",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="idempotency_incomplete",
            message=message,
            status_code=503,
            details=details,
        )


class PermissionDeniedException(ForbiddenException):
    def __init__(
        self,
        message: str = "Permission denied",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="permission_denied", message=message, details=details)


class InvalidJoinCodeException(NotFoundException):
    def __init__(
        self,
        message: str = "No store matches the provided join code",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_join_code", message=message, details=details)


class AlreadyStoreMemberException(ConflictException):
    def __init__(
        self,
        message: str = "User is already a member of this store",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="already_store_member", message=message, details=details)


class AccessRequestPendingException(ConflictException):
    def __init__(
        self,
        message: str = "An access request for this store is already pending",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="access_request_pending", message=message, details=details)


class AccessRequestDecidedException(ConflictException):
    def __init__(
        self,
        message: str = "This access request has already been decided",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="access_request_decided", message=message, details=details)


class OwnerMembershipImmutableException(ConflictException):
    def __init__(
        self,
        message: str = "Owner membership cannot be modified or suspended",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="owner_membership_immutable", message=message, details=details)


class SoleStoreOwnerCannotDeleteAccountException(ConflictException):
    def __init__(
        self,
        stores: list[dict[str, str]],
    ) -> None:
        super().__init__(
            code="sole_store_owner_cannot_delete_account",
            message=(
                "You are the only owner of a store that still has other members. "
                "Transfer ownership or remove those members before deleting your "
                "account."
            ),
            details={"stores": stores},
        )


class DisplayNameRequiredException(ValidationException):
    def __init__(
        self,
        message: str = "display_name is required for new user profile",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="display_name_required", message=message, details=details)


class RoleRequiredException(ValidationException):
    def __init__(
        self,
        message: str = "At least one role is required for staff membership",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="role_required", message=message, details=details)


class InvalidRoleException(ValidationException):
    def __init__(
        self,
        message: str = "One or more role codes are invalid",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_role", message=message, details=details)


class InvalidImageException(AppException):
    def __init__(
        self,
        message: str = "The image could not be read",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_image", message=message, status_code=422, details=details)


class ImageLimitReachedException(ConflictException):
    def __init__(
        self,
        message: str = "This product already has the maximum number of photos",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="image_limit_reached", message=message, details=details)


class MatchingUnavailableException(AppException):
    def __init__(
        self,
        message: str = "Product suggestions are not available right now",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(
            code="matching_unavailable", message=message, status_code=503, details=details
        )


class DraftNotSynchronizedException(ConflictException):
    def __init__(
        self,
        message: str = "draft_not_synchronized",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="draft_not_synchronized", message=message, details=details)


class DraftOwnedByAnotherDeviceException(ConflictException):
    def __init__(
        self,
        message: str = "draft_owned_by_another_device",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="draft_owned_by_another_device", message=message, details=details)


class DraftOwnedByAnotherUserException(ConflictException):
    def __init__(
        self,
        message: str = "draft_owned_by_another_user",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="draft_owned_by_another_user", message=message, details=details)


class OrderNotFoundException(NotFoundException):
    def __init__(
        self, message: str = "Order not found", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="order_not_found", message=message, details=details)


class OrderInvalidTransitionException(ConflictException):
    def __init__(
        self, message: str = "Invalid order transition", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="order_invalid_transition", message=message, details=details)


class EmptyOrderException(ValidationException):
    def __init__(
        self,
        message: str = "Order must contain at least one line",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="empty_order", message=message, details=details)


class DeliveryAddressRequiredException(ValidationException):
    def __init__(
        self, message: str = "Delivery address is required", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="delivery_address_required", message=message, details=details)


class InvalidPackLinesException(ValidationException):
    def __init__(
        self,
        message: str = "Pack lines do not match the order",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_pack_lines", message=message, details=details)


class InvalidPackedQuantityException(ValidationException):
    def __init__(
        self, message: str = "Invalid packed quantity", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="invalid_packed_quantity", message=message, details=details)


class NothingPackedException(ConflictException):
    def __init__(
        self, message: str = "Nothing was packed", details: dict[str, Any] | None = None
    ) -> None:
        super().__init__(code="nothing_packed", message=message, details=details)


class BotKeyLimitException(ConflictException):
    def __init__(
        self,
        message: str = "A store can have at most two active bot keys",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="bot_key_limit", message=message, details=details)


class BotKeyNotFoundException(NotFoundException):
    def __init__(
        self,
        message: str = "Bot key not found",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="bot_key_not_found", message=message, details=details)


class BotKeyRequiredException(UnauthorizedException):
    def __init__(
        self,
        message: str = "X-Bot-Key header is required",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="bot_key_required", message=message, details=details)


class InvalidBotKeyException(UnauthorizedException):
    def __init__(
        self,
        message: str = "Bot key is invalid or revoked",
        details: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(code="invalid_bot_key", message=message, details=details)


class OrderTotalChangedException(ConflictException):
    def __init__(
        self,
        details: dict[str, Any],
        message: str = "The order total changed since the customer saw it",
    ) -> None:
        super().__init__(code="order_total_changed", message=message, details=details)
