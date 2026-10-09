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
  });
}

final class NotFoundException extends AppException {
  const NotFoundException(
    super.message, {
    super.code = 'not_found',
    super.details,
  });
}

final class InsufficientStockException extends AppException {
  const InsufficientStockException(
    super.message, {
    super.code = 'insufficient_stock',
    super.details,
  });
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
