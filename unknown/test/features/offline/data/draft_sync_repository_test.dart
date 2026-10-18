import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/offline/data/draft_sync_repository.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';

final DateTime testNow = DateTime.utc(2026, 6, 1, 12);

DraftOutboxOperation operation({
  String operationId = 'op-1',
  String billId = 'bill-1',
  String deviceId = 'device-1',
  int deviceSequence = 1,
  DraftOperationType type = DraftOperationType.addLine,
  int? baseVersion = 2,
  Map<String, dynamic>? payload,
}) {
  return DraftOutboxOperation(
    operationId: operationId,
    storeId: 'store-A',
    billId: billId,
    deviceId: deviceId,
    deviceSequence: deviceSequence,
    type: type,
    baseVersion: baseVersion,
    payload: payload ?? const {'line_id': 'line-1', 'base_quantity': 3},
    occurredAt: testNow,
  );
}

/// A remote draft reader that never reaches the network in these tests.
final class _NoopRemote
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      const BillPage(items: []);

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) async => const BillPage(items: []);

  @override
  Future<Bill?> getById(String billId) async => null;

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async =>
      throw UnimplementedError();

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async => throw UnimplementedError();
}

Map<String, dynamic> fullBillJson({
  String id = 'bill-1',
  int number = 104,
  int version = 3,
  List<Map<String, dynamic>>? lines,
}) => {
  'id': id,
  'number': number,
  'status': 'draft',
  'display_name': 'Counter',
  'version': version,
  'created_at': '2026-10-18T08:00:00Z',
  'updated_at': '2026-10-18T08:31:00Z',
  'completed_at': null,
  'owner_device_id': 'device-1',
  'last_device_sequence': 81,
  'lines':
      lines ??
      [
        {
          'id': 'line-1',
          'bill_id': id,
          'product_id': 'p-rice',
          'product_name': 'Rice',
          'selling_option_id': 'opt-standard',
          'selling_option_label': 'Standard',
          'base_units_per_input_unit': 1,
          'base_quantity': 25000,
          'unit_price_paise': 1000,
          'priced_base_quantity': 1,
          'line_total_paise': 25000,
          'created_at': '2026-10-18T08:30:00Z',
          'selling_option_kind': 'measured',
          'product_base_unit': 'gram',
        },
      ],
};

void main() {
  const config = AppConfig(apiBaseUrl: 'http://test-server:8000');
  late List<http.Request> requests;
  late List<Object> responses;

  ApiClient client() => ApiClient(
    config: config,
    httpClient: MockClient((request) async {
      requests.add(request);
      final next = responses.isEmpty
          ? http.Response(jsonEncode({'results': []}), 200)
          : responses.removeAt(0);
      if (next is http.Response) return next;
      throw next;
    }),
    tokenProvider: ({forceRefresh = false}) async => 'test-token',
    storeIdProvider: () => 'store-A',
  );

  DraftSyncRepository repository() =>
      DraftSyncRepository(apiClient: client(), remoteDrafts: _NoopRemote());

  setUp(() {
    requests = [];
    responses = [];
  });

  test('push pins the operation payload, ordering, and headers', () async {
    responses.add(
      http.Response(
        jsonEncode({
          'server_time': '2026-10-18T08:31:00Z',
          'results': [
            {
              'operation_id': 'op-1',
              'status': 'applied',
              'bill_id': 'bill-1',
              'server_version': 3,
              'bill': {'id': 'bill-1', 'number': 104, 'version': 3},
            },
          ],
        }),
        200,
      ),
    );

    final response = await repository().push([
      operation(
        operationId: 'op-1',
        deviceSequence: 81,
        type: DraftOperationType.create,
        baseVersion: null,
        payload: const {'display_name': 'Counter'},
      ),
      operation(
        operationId: 'op-2',
        deviceSequence: 82,
        type: DraftOperationType.addLine,
        baseVersion: 2,
        payload: const {
          'line_id': 'line-1',
          'product_id': 'p-rice',
          'selling_option_id': 'opt-standard',
          'base_quantity': 25000,
        },
      ),
    ]);

    expect(requests, hasLength(1));
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/api/v1/bills/draft-sync');
    expect(request.headers['X-Device-ID'], 'device-1');
    expect(request.headers['Authorization'], 'Bearer test-token');
    expect(request.headers['X-Store-ID'], 'store-A');

    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['operations'], [
      {
        'operation_id': 'op-1',
        'bill_id': 'bill-1',
        'device_id': 'device-1',
        'device_sequence': 81,
        'type': 'create',
        'base_version': null,
        'occurred_at': '2026-06-01T12:00:00.000Z',
        'payload': {'display_name': 'Counter'},
      },
      {
        'operation_id': 'op-2',
        'bill_id': 'bill-1',
        'device_id': 'device-1',
        'device_sequence': 82,
        'type': 'add_line',
        'base_version': 2,
        'occurred_at': '2026-06-01T12:00:00.000Z',
        'payload': {
          'line_id': 'line-1',
          'product_id': 'p-rice',
          'selling_option_id': 'opt-standard',
          'base_quantity': 25000,
        },
      },
    ]);

    expect(response.serverTime, DateTime.utc(2026, 10, 18, 8, 31));
    expect(response.results, hasLength(1));
    expect(response.results.single.status, DraftSyncOperationStatus.applied);
    expect(response.results.single.serverVersion, 3);
    expect(response.results.single.number, 104);
    expect(response.results.single.bill, isNull);
    expect(response.results.single.status.isAcknowledged, isTrue);
  });

  test('push refuses more than 100 operations before any HTTP call', () async {
    final operations = [
      for (var i = 1; i <= 101; i++)
        operation(operationId: 'op-$i', deviceSequence: i),
    ];

    await expectLater(
      repository().push(operations),
      throwsA(isA<ArgumentError>()),
    );
    expect(requests, isEmpty);
  });

  test(
    'push refuses a batch that is not one strictly ascending device',
    () async {
      await expectLater(
        repository().push([
          operation(operationId: 'op-1', deviceSequence: 5),
          operation(operationId: 'op-2', deviceSequence: 5),
        ]),
        throwsA(isA<ArgumentError>()),
      );

      await expectLater(
        repository().push([
          operation(operationId: 'op-1', deviceId: 'device-1'),
          operation(
            operationId: 'op-2',
            deviceId: 'device-2',
            deviceSequence: 2,
          ),
        ]),
        throwsA(isA<ArgumentError>()),
      );
      expect(requests, isEmpty);
    },
  );

  test('push maps all four result statuses and full bill mapping', () async {
    responses.add(
      http.Response(
        jsonEncode({
          'results': [
            {
              'operation_id': 'op-1',
              'status': 'applied',
              'bill_id': 'bill-1',
              'server_version': 3,
              'bill': fullBillJson(),
            },
            {
              'operation_id': 'op-2',
              'status': 'duplicate',
              'bill_id': 'bill-1',
              'server_version': 3,
            },
            {
              'operation_id': 'op-3',
              'status': 'rejected',
              'bill_id': 'bill-2',
              'error_code': 'product_inactive',
              'error_message': 'The product is no longer sellable.',
            },
            {
              'operation_id': 'op-4',
              'status': 'conflict',
              'bill_id': 'bill-3',
              'error_code': 'version_conflict',
            },
          ],
        }),
        200,
      ),
    );

    final response = await repository().push([
      operation(operationId: 'op-1', deviceSequence: 1),
      operation(operationId: 'op-2', deviceSequence: 2),
      operation(operationId: 'op-3', billId: 'bill-2', deviceSequence: 3),
      operation(operationId: 'op-4', billId: 'bill-3', deviceSequence: 4),
    ]);

    expect(response.results.map((r) => r.status), [
      DraftSyncOperationStatus.applied,
      DraftSyncOperationStatus.duplicate,
      DraftSyncOperationStatus.rejected,
      DraftSyncOperationStatus.conflict,
    ]);

    final applied = response.results.first;
    expect(applied.bill, isNotNull);
    expect(applied.bill!.number, 104);
    expect(applied.bill!.serverVersion, 3);
    expect(applied.bill!.lines, hasLength(1));
    expect(applied.bill!.lines.single.baseQuantity, 25000);
    expect(applied.bill!.lines.single.lineTotalPaise, 25000);
    expect(applied.bill!.lastDeviceSequence, 81);

    expect(response.results[1].status.isAcknowledged, isTrue);
    expect(response.results[2].status.isAcknowledged, isFalse);
    expect(response.results[2].errorCode, 'product_inactive');
    expect(
      response.results[2].errorMessage,
      'The product is no longer sellable.',
    );
    expect(response.results[3].errorCode, 'version_conflict');
  });

  test(
    'push maps network and infrastructure failures to transport errors',
    () async {
      responses
        ..add(const SocketException('no route to host'))
        ..add(http.Response(jsonEncode({'detail': 'boom'}), 500));

      await expectLater(
        repository().push([operation()]),
        throwsA(
          isA<DraftSyncTransportException>().having(
            (e) => e.message,
            'message',
            isNot(contains('test-token')),
          ),
        ),
      );
      await expectLater(
        repository().push([operation()]),
        throwsA(isA<DraftSyncTransportException>()),
      );
    },
  );

  test(
    'transferOwnership sends device header, If-Match and idempotency',
    () async {
      responses.add(http.Response(jsonEncode(fullBillJson()), 200));

      final bill = await repository().transferOwnership(
        billId: 'bill-1',
        billVersion: 3,
        deviceId: 'device-1',
        idempotencyKey: 'claim-1',
      );

      final request = requests.single;
      expect(request.method, 'PUT');
      expect(request.url.path, '/api/v1/bills/bill-1/owner-device');
      expect(request.headers['If-Match'], '3');
      expect(request.headers['Idempotency-Key'], 'claim-1');
      expect(jsonDecode(request.body), {'device_id': 'device-1'});
      expect(bill.number, 104);
      expect(bill.lines, hasLength(1));
    },
  );

  test('listServerDrafts delegates to the remote draft adapter', () async {
    final response = await repository().listServerDrafts(cursor: 'c1');
    expect(response.items, isEmpty);
    expect(requests, isEmpty);
  });
}
