import 'dart:convert';

import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/remote_billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';

/// A draft-sync batch did not reach the server or failed at the infrastructure
/// level. The same stable operation ids must be retried unchanged.
class DraftSyncTransportException implements Exception {
  const DraftSyncTransportException(this.message);

  final String message;

  @override
  String toString() => 'DraftSyncTransportException: $message';
}

/// The per-operation outcome of a pushed draft-sync batch.
enum DraftSyncOperationStatus {
  applied,
  duplicate,
  rejected,
  conflict;

  static DraftSyncOperationStatus fromWire(String value) => switch (value) {
    'applied' => DraftSyncOperationStatus.applied,
    'duplicate' => DraftSyncOperationStatus.duplicate,
    'rejected' => DraftSyncOperationStatus.rejected,
    'conflict' => DraftSyncOperationStatus.conflict,
    _ => throw FormatException('Unknown draft-sync status "$value"'),
  };

  /// `applied` and `duplicate` both mean the operation is committed server-side.
  bool get isAcknowledged =>
      this == DraftSyncOperationStatus.applied ||
      this == DraftSyncOperationStatus.duplicate;
}

/// One operation's server acknowledgement, including the authoritative bill when
/// the server returned a full body.
final class DraftSyncResult {
  const DraftSyncResult({
    required this.operationId,
    required this.status,
    this.billId,
    this.serverVersion,
    this.number,
    this.bill,
    this.errorCode,
    this.errorMessage,
  });

  final String operationId;
  final DraftSyncOperationStatus status;
  final String? billId;
  final int? serverVersion;

  /// The server-allocated human bill number from this acknowledgement.
  final int? number;

  /// The full authoritative bill when the response carried one.
  final Bill? bill;

  final String? errorCode;
  final String? errorMessage;
}

/// The parsed body of a draft-sync push.
final class DraftSyncResponse {
  const DraftSyncResponse({required this.results, this.serverTime});

  final List<DraftSyncResult> results;
  final DateTime? serverTime;
}

/// Maps one persisted outbox row to its wire operation.
DraftOutboxOperation draftOutboxOperationFromRow(DraftOutboxOperationRow row) {
  final decoded = jsonDecode(row.payloadJson);
  return DraftOutboxOperation(
    operationId: row.operationId,
    storeId: row.storeId,
    billId: row.billId,
    deviceId: row.deviceId,
    deviceSequence: row.deviceSequence,
    type: DraftOperationType.fromWire(row.operationType),
    baseVersion: row.baseVersion,
    payload: decoded is Map
        ? decoded.cast<String, dynamic>()
        : <String, dynamic>{},
    occurredAt: row.occurredAt,
  );
}

/// The draft-sync API adapter plus legacy device handoff.
///
/// This is the only place that knows the draft-sync wire shape. It never decides
/// retry, sequence, or conflict policy; the coordinator owns those.
class DraftSyncRepository {
  DraftSyncRepository({required this.apiClient, required this.remoteDrafts});

  final ApiClient apiClient;

  /// The remote draft reader used for the server-draft pull.
  final BillingRepository remoteDrafts;

  /// The backend processes at most 100 operations per request.
  static const int maxBatchSize = 100;

  /// Pushes one ordered batch of draft operations.
  ///
  /// The batch must target a single device and carry strictly ascending,
  /// unique device sequences, matching the backend contract. A transport or
  /// infrastructure failure throws [DraftSyncTransportException] so the caller
  /// retries the identical operations.
  Future<DraftSyncResponse> push(List<DraftOutboxOperation> operations) async {
    if (operations.isEmpty) return const DraftSyncResponse(results: []);
    if (operations.length > maxBatchSize) {
      throw ArgumentError.value(
        operations.length,
        'operations',
        'A draft-sync batch may carry at most $maxBatchSize operations.',
      );
    }
    final deviceId = operations.first.deviceId;
    var previousSequence = 0;
    for (final operation in operations) {
      if (operation.deviceId != deviceId) {
        throw ArgumentError('A draft-sync batch must target a single device.');
      }
      if (operation.deviceSequence <= previousSequence) {
        throw ArgumentError(
          'Draft-sync operations must carry strictly ascending device '
          'sequences.',
        );
      }
      previousSequence = operation.deviceSequence;
    }

    final body = <String, dynamic>{
      'operations': [for (final operation in operations) operation.toJson()],
    };
    final response = await _send(
      () => apiClient.post(
        '/api/v1/bills/draft-sync',
        body: body,
        headers: {'X-Device-ID': deviceId},
      ),
    );
    if (response is! Map<String, dynamic>) {
      throw const DraftSyncTransportException(
        'The draft-sync endpoint returned an unexpected body.',
      );
    }
    return _parseResponse(response);
  }

  /// Pages the server's drafts (newest first) through the remote adapter.
  Future<BillPage> listServerDrafts({String? cursor}) {
    return remoteDrafts.listDrafts(cursor: cursor);
  }

  /// Moves sync coordination for [billId] to [deviceId]. Authorization remains
  /// tied to the draft's creator user.
  Future<Bill> transferOwnership({
    required String billId,
    required int billVersion,
    required String deviceId,
    required String idempotencyKey,
  }) async {
    final response = await _send(
      () => apiClient.put(
        '/api/v1/bills/$billId/owner-device',
        body: {'device_id': deviceId},
        ifMatch: billVersion,
        idempotencyKey: idempotencyKey,
      ),
    );
    if (response is! Map<String, dynamic>) {
      throw const DraftSyncTransportException(
        'The ownership transfer returned an unexpected body.',
      );
    }
    return mapBillFromServerJson(response);
  }

  DraftSyncResponse _parseResponse(Map<String, dynamic> json) {
    final resultsRaw = json['results'];
    final results = <DraftSyncResult>[];
    if (resultsRaw is List) {
      for (final item in resultsRaw) {
        if (item is Map<String, dynamic>) {
          results.add(_parseResult(item));
        }
      }
    }
    final serverTimeRaw = json['server_time'];
    return DraftSyncResponse(
      results: results,
      serverTime: serverTimeRaw is String
          ? DateTime.parse(serverTimeRaw).toUtc()
          : null,
    );
  }

  DraftSyncResult _parseResult(Map<String, dynamic> json) {
    final operationId = json['operation_id'] as String?;
    final status = json['status'] as String?;
    if (operationId == null || status == null) {
      throw const FormatException(
        'A draft-sync result needs an operation_id and a status.',
      );
    }

    Bill? bill;
    final billRaw = json['bill'];
    if (billRaw is Map<String, dynamic> && billRaw['lines'] is List) {
      bill = mapBillFromServerJson(billRaw);
    }

    String? errorCode = json['error_code'] as String?;
    String? errorMessage = json['error_message'] as String?;
    final errorRaw = json['error'];
    if (errorRaw is Map<String, dynamic>) {
      errorCode ??= errorRaw['code'] as String?;
      errorMessage ??= errorRaw['message'] as String?;
    }

    return DraftSyncResult(
      operationId: operationId,
      status: DraftSyncOperationStatus.fromWire(status),
      billId: (json['bill_id'] ?? billRaw?['id'] ?? bill?.id) as String?,
      serverVersion:
          json['server_version'] as int? ??
          (billRaw is Map ? billRaw['version'] as int? : null) ??
          bill?.serverVersion,
      number:
          json['number'] as int? ??
          (billRaw is Map ? billRaw['number'] as int? : null) ??
          bill?.number,
      bill: bill,
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }

  Future<dynamic> _send(Future<dynamic> Function() request) async {
    try {
      return await request();
    } on NetworkUnavailableException catch (error) {
      throw DraftSyncTransportException(error.message);
    } on AppException catch (error) {
      // Permission/session/infrastructure failures are not per-operation
      // rejections: the batch must be retried unchanged.
      throw DraftSyncTransportException(error.message);
    }
  }
}
