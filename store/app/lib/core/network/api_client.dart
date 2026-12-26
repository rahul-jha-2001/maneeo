import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:maneeo/core/config/app_config.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:uuid/uuid.dart';

typedef TokenProvider = Future<String?> Function({bool forceRefresh});
typedef StoreIdProvider = String? Function();
typedef SessionExpiredCallback = void Function();
typedef PermissionDeniedCallback = void Function();

class ApiClient {
  ApiClient({
    required this.config,
    required this.tokenProvider,
    required this.storeIdProvider,
    this.onSessionExpired,
    this.onPermissionDenied,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : _httpClient = httpClient ?? http.Client();

  final AppConfig config;
  final TokenProvider tokenProvider;
  final StoreIdProvider storeIdProvider;
  final SessionExpiredCallback? onSessionExpired;
  final PermissionDeniedCallback? onPermissionDenied;
  final http.Client _httpClient;
  final Duration timeout;

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    return _sendWithRetry(
      method: 'GET',
      path: path,
      queryParams: queryParams,
      headers: headers,
      includeStoreContext: includeStoreContext,
    );
  }

  Future<dynamic> post(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    return _sendWithRetry(
      method: 'POST',
      path: path,
      body: body,
      idempotencyKey: idempotencyKey,
      ifMatch: ifMatch,
      headers: headers,
      includeStoreContext: includeStoreContext,
    );
  }

  Future<dynamic> patch(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    return _sendWithRetry(
      method: 'PATCH',
      path: path,
      body: body,
      idempotencyKey: idempotencyKey,
      ifMatch: ifMatch,
      headers: headers,
      includeStoreContext: includeStoreContext,
    );
  }

  Future<dynamic> put(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    return _sendWithRetry(
      method: 'PUT',
      path: path,
      body: body,
      idempotencyKey: idempotencyKey,
      ifMatch: ifMatch,
      headers: headers,
      includeStoreContext: includeStoreContext,
    );
  }

  Future<dynamic> delete(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    return _sendWithRetry(
      method: 'DELETE',
      path: path,
      body: body,
      idempotencyKey: idempotencyKey,
      ifMatch: ifMatch,
      headers: headers,
      includeStoreContext: includeStoreContext,
    );
  }

  Future<dynamic> _sendWithRetry({
    required String method,
    required String path,
    Map<String, dynamic>? queryParams,
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
    bool isRetry = false,
  }) async {
    final requestHeaders = <String, String>{'Accept': 'application/json'};
    if (body != null) {
      requestHeaders['Content-Type'] = 'application/json';
    }
    requestHeaders.addAll(
      await _authHeaders(
        forceRefresh: isRetry,
        includeStoreContext: includeStoreContext,
      ),
    );
    if (idempotencyKey != null) {
      requestHeaders['Idempotency-Key'] = idempotencyKey;
    }
    if (ifMatch != null) {
      requestHeaders['If-Match'] = ifMatch.toString();
    }
    if (headers != null) {
      requestHeaders.addAll(headers);
    }

    final request = http.Request(method, _buildUri(path, queryParams));
    request.headers.addAll(requestHeaders);
    if (body != null) {
      request.body = jsonEncode(body);
    }
    final response = await _sendRaw(request);

    if (response.statusCode == 401 && !isRetry) {
      // Force refresh token once and retry
      return _sendWithRetry(
        method: method,
        path: path,
        queryParams: queryParams,
        body: body,
        idempotencyKey: idempotencyKey,
        ifMatch: ifMatch,
        headers: headers,
        includeStoreContext: includeStoreContext,
        isRetry: true,
      );
    }
    return _decodeOrThrow(response);
  }

  Future<dynamic> postMultipart(
    String path, {
    required String fieldName,
    required List<int> bytes,
    required String filename,
    String contentType = 'image/jpeg',
    bool isRetry = false,
  }) async {
    final headers = await _authHeaders(forceRefresh: isRetry);
    headers['Accept'] = 'application/json';
    final request = http.MultipartRequest('POST', _buildUri(path, null))
      ..headers.addAll(headers)
      ..files.add(
        http.MultipartFile.fromBytes(
          fieldName,
          bytes,
          filename: filename,
          contentType: MediaType.parse(contentType),
        ),
      );
    final response = await _sendRaw(request);
    if (response.statusCode == 401 && !isRetry) {
      return postMultipart(
        path,
        fieldName: fieldName,
        bytes: bytes,
        filename: filename,
        contentType: contentType,
        isRetry: true,
      );
    }
    return _decodeOrThrow(response);
  }

  Future<Uint8List> getBytes(
    String path, {
    Map<String, dynamic>? queryParams,
    bool isRetry = false,
  }) async {
    final headers = await _authHeaders(forceRefresh: isRetry);
    final request = http.Request('GET', _buildUri(path, queryParams))
      ..headers.addAll(headers);
    final response = await _sendRaw(request);
    if (response.statusCode == 401 && !isRetry) {
      return getBytes(path, queryParams: queryParams, isRetry: true);
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    _decodeOrThrow(response);
    throw const UnexpectedServerException('Unreachable');
  }

  Future<Map<String, String>> _authHeaders({
    bool forceRefresh = false,
    bool includeStoreContext = true,
  }) async {
    final token = await tokenProvider(forceRefresh: forceRefresh);
    // One id per request lets a phone-side failure be found in the backend logs
    // and traces (the backend echoes it back and stamps it on every log line).
    final result = <String, String>{'X-Request-ID': const Uuid().v4()};
    if (token != null) {
      result['Authorization'] = 'Bearer $token';
    }
    if (includeStoreContext) {
      final storeId = storeIdProvider();
      if (storeId != null) {
        result['X-Store-ID'] = storeId;
      }
    }
    return result;
  }

  /// Prints one logcat line per request (method, path, status, time, request
  /// id) so a phone run can be matched with server traces. Off unless built
  /// with --dart-define=HTTP_TIMING_LOG=true. Paths only: query strings can
  /// hold search text such as customer names.
  static const bool _timingLog = bool.fromEnvironment('HTTP_TIMING_LOG');

  Future<http.Response> _sendRaw(http.BaseRequest request) async {
    final watch = _timingLog ? (Stopwatch()..start()) : null;
    var status = 'error';
    try {
      final streamed = await _httpClient.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      status = '${response.statusCode}';
      return response;
    } on SocketException {
      throw const NetworkUnavailableException();
    } on http.ClientException {
      throw const NetworkUnavailableException();
    } on TimeoutException {
      throw const NetworkUnavailableException(
        'Request timed out. Please try again.',
      );
    } catch (e) {
      if (e is AppException) rethrow;
      throw NetworkUnavailableException(e.toString());
    } finally {
      if (watch != null) {
        // ignore: avoid_print
        print(
          'HTTP_TIMING ${request.method} ${request.url.path} $status '
          '${watch.elapsedMilliseconds}ms '
          'rid=${request.headers['X-Request-ID'] ?? '-'}',
        );
      }
    }
  }

  /// Decodes a 2xx JSON response (204/empty -> null); otherwise throws.
  dynamic _decodeOrThrow(http.Response response) {
    if (response.statusCode == 401) {
      onSessionExpired?.call();
      throw const AuthRequiredException();
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.statusCode == 204 || response.body.isEmpty) {
        return null;
      }
      try {
        return jsonDecode(utf8.decode(response.bodyBytes));
      } catch (e) {
        throw const UnexpectedServerException(
          'Invalid JSON response received from server.',
        );
      }
    }
    _handleErrorResponse(response);
  }

  Uri _buildUri(String path, Map<String, dynamic>? queryParams) {
    final base = Uri.parse(config.apiBaseUrl);
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return base.replace(
      path: '${base.path}$normalizedPath'.replaceAll('//', '/'),
      queryParameters: queryParams?.isNotEmpty == true ? queryParams : null,
    );
  }

  void _handleErrorResponse(http.Response response) {
    String? code;
    String message = 'Server error (${response.statusCode})';
    Map<String, dynamic>? details;

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic> &&
          decoded['error'] is Map<String, dynamic>) {
        final err = decoded['error'] as Map<String, dynamic>;
        code = err['code'] as String?;
        message = err['message'] as String? ?? message;
        if (err['details'] is Map<String, dynamic>) {
          details = err['details'] as Map<String, dynamic>;
        }
      } else if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        message = decoded['detail'].toString();
      }
    } catch (_) {
      // Body was not JSON, keep generic status message to avoid leaking raw HTML/traces
      message = 'Server error (${response.statusCode})';
    }

    if (code == 'duplicate_barcode') {
      throw DuplicateBarcodeException(message, details);
    } else if (code == 'selling_option_inactive') {
      throw SellingOptionInactiveException(message, details);
    } else if (code == 'invalid_fixed_quantity') {
      throw InvalidFixedQuantityException(message, details);
    } else if (code == 'base_unit_locked') {
      throw BaseUnitLockedException(message, details);
    } else if (code == 'invalid_stock_receipt') {
      throw InvalidStockReceiptException(message, details);
    }

    switch (response.statusCode) {
      case 400:
        if (code == 'empty_bill') {
          throw EmptyBillException(message, details);
        } else if (code == 'cash_received_too_low') {
          throw CashReceivedTooLowException(message, details);
        } else if (code == 'upi_not_configured') {
          throw UpiNotConfiguredException(message, details);
        } else if (code == 'invalid_checkout') {
          throw InvalidCheckoutException(message, details);
        } else if (code == 'idempotency_key_required' ||
            code == 'invalid_idempotency_key') {
          throw ValidationException(message, code: code, details: details);
        }
        throw ValidationException(
          message,
          code: code ?? 'bad_request',
          details: details,
        );
      case 401:
        throw AuthRequiredException(message, code);
      case 403:
        onPermissionDenied?.call();
        throw const PermissionDeniedException();
      case 404:
        if (code == 'customer_not_found') {
          throw CustomerNotFoundException(message, details);
        } else if (code == 'invalid_join_code') {
          throw const InvalidJoinCodeException();
        }
        throw NotFoundException(message, code: code, details: details);
      case 409:
        if (code == 'version_conflict') {
          throw VersionConflictException(message);
        } else if (code == 'draft_not_synchronized') {
          throw DraftNotSynchronizedException(message, details);
        } else if (code == 'draft_owned_by_another_device') {
          throw DraftOwnedByAnotherDeviceException(message, details);
        } else if (code == 'draft_owned_by_another_user') {
          throw DraftOwnedByAnotherUserException(message, details);
        } else if (code == 'customer_phone_conflict') {
          throw CustomerPhoneConflictException(message, details);
        } else if (code == 'bill_not_draft') {
          throw BillNotDraftException(message, details);
        } else if (code == 'idempotency_conflict') {
          throw IdempotencyConflictException(message);
        } else if (code == 'phone_number_conflict') {
          throw PhoneNumberConflictException(message);
        } else if (code == 'already_store_member') {
          throw const AlreadyStoreMemberException();
        } else if (code == 'access_request_pending') {
          throw const AccessRequestPendingException();
        } else if (code == 'access_request_decided') {
          throw const AccessRequestDecidedException();
        } else if (code == 'owner_membership_immutable') {
          throw const OwnerMembershipImmutableException();
        } else if (code == 'product_inactive') {
          throw ProductInactiveException(message, details);
        } else if (code == 'product_not_deletable') {
          final reasonsList = details?['reasons'];
          final reasons = (reasonsList is List)
              ? reasonsList.map((e) => e.toString()).toList()
              : const <String>[];
          throw ProductNotDeletableException(message, reasons, details);
        } else if (code == 'sole_store_owner_cannot_delete_account') {
          final storesValue = details?['stores'];
          final storeNames = storesValue is List
              ? storesValue
                    .whereType<Map>()
                    .map((store) => store['store_name']?.toString() ?? '')
                    .where((name) => name.isNotEmpty)
                    .toList()
              : const <String>[];
          throw SoleStoreOwnerCannotDeleteAccountException(
            message,
            storeNames,
            details,
          );
        } else if (code == 'insufficient_stock') {
          final shortage = StockShortage.tryParse(details);
          if (shortage != null) {
            throw InsufficientStockException(
              message,
              shortage: shortage,
              code: code,
              details: details,
            );
          }
          developer.log(
            'insufficient_stock response had missing or malformed details',
            name: 'ApiClient',
            level: 900,
          );
        }
        throw ConflictException(message, code, details);
      case 412:
        throw VersionConflictException(message);
      case 422:
        if (code == 'invalid_credit_due_date') {
          throw InvalidCreditDueDateException(message, details);
        } else if (code == 'initial_store_required') {
          throw InitialStoreRequiredException(message);
        } else if (code == 'display_name_required') {
          throw const DisplayNameRequiredException();
        } else if (code == 'role_required') {
          throw const RoleRequiredException();
        } else if (code == 'invalid_role') {
          throw const InvalidRoleException();
        }
        throw ValidationException(
          message,
          code: code ?? 'validation_error',
          details: details,
        );
      case 503:
        throw ServerUnavailableException(message);
      default:
        throw UnexpectedServerException(message, code, details);
    }
  }

  void close() {
    _httpClient.close();
  }
}
