import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/remote_billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/inventory/domain/product.dart';

void main() {
  const config = AppConfig(apiBaseUrl: 'http://test-server:8000');
  final recordedRequests = <http.Request>[];

  late ApiClient apiClient;
  late RemoteBillingRepository repository;

  setUp(() {
    recordedRequests.clear();
    final mockClient = MockClient((request) async {
      recordedRequests.add(request);

      final path = request.url.path;
      if (path == '/api/v1/bills' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'bill-1',
                'number': 101,
                'status': 'draft',
                'display_name': 'Counter 1',
                'version': 3,
                'total_paise': 5000,
                'creator_user_id': 'u-1',
                'created_at': '2026-10-10T10:00:00Z',
                'updated_at': '2026-10-10T10:05:00Z',
                'completed_at': null,
                'lines': [],
                'customer': null,
                'settlement': null,
              },
            ],
            'next_cursor': 'cursor-xyz-123',
          }),
          200,
        );
      }

      if (path.startsWith('/api/v1/bills/') && request.method == 'PATCH') {
        return http.Response(
          jsonEncode({
            'id': 'bill-1',
            'number': 101,
            'status': 'draft',
            'display_name': 'Renamed Bill',
            'version': 4,
            'total_paise': 0,
            'creator_user_id': 'u-1',
            'created_at': '2026-10-10T10:00:00Z',
            'updated_at': '2026-10-10T10:06:00Z',
            'lines': [],
          }),
          200,
        );
      }

      if (path.endsWith('/checkout') && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'id': 'bill-1',
            'number': 101,
            'status': 'completed',
            'display_name': null,
            'version': 5,
            'total_paise': 4500,
            'creator_user_id': 'u-1',
            'created_at': '2026-10-10T10:00:00Z',
            'updated_at': '2026-10-10T10:10:00Z',
            'completed_at': '2026-10-10T10:10:00Z',
            'lines': [],
            'customer': {
              'id': 'c-1',
              'phone_number': '+919876543210',
              'display_name': 'Anita',
            },
            'settlement': {
              'id': 's-1',
              'store_id': 'st-1',
              'bill_id': 'bill-1',
              'method': 'cash',
              'status': 'paid',
              'amount_due_paise': 4500,
              'amount_tendered_paise': 5000,
              'change_due_paise': 500,
              'customer_id': 'c-1',
              'recorded_by_user_id': 'u-1',
              'created_at': '2026-10-10T10:10:00Z',
            },
          }),
          200,
        );
      }

      return http.Response(jsonEncode({'detail': 'Not found'}), 404);
    });

    apiClient = ApiClient(
      config: config,
      httpClient: mockClient,
      tokenProvider: ({forceRefresh = false}) async => 'test-token',
      storeIdProvider: () => 'store-1',
    );
    repository = RemoteBillingRepository(apiClient: apiClient);
  });

  test(
    'listDrafts sends query params and returns BillPage with nextCursor',
    () async {
      final page = await repository.listDrafts(limit: 50, cursor: 'prev-token');

      expect(recordedRequests, hasLength(1));
      final req = recordedRequests.single;
      expect(req.method, 'GET');
      expect(req.url.path, '/api/v1/bills');
      expect(req.url.queryParameters['status'], 'draft');
      expect(req.url.queryParameters['sort'], 'updated_at_desc');
      expect(req.url.queryParameters['limit'], '50');
      expect(req.url.queryParameters['cursor'], 'prev-token');

      expect(page.items, hasLength(1));
      expect(page.items.single.id, 'bill-1');
      expect(page.items.single.displayName, 'Counter 1');
      expect(page.items.single.version, 3);
      expect(page.items.single.creatorUserId, 'u-1');
      expect(page.nextCursor, 'cursor-xyz-123');
    },
  );

  group('listBills', () {
    test('sends typed filters with newest-first sort', () async {
      await repository.listBills(
        query: BillHistoryQuery(
          status: 'completed',
          method: SettlementMethod.credit,
          settlementStatus: SettlementStatus.outstanding,
          customerId: 'c-9',
          search: 'Anita',
          dateFrom: DateTime(2026, 10, 1),
          dateTo: DateTime(2026, 10, 15),
          limit: 20,
          cursor: '150',
        ),
      );

      final req = recordedRequests.single;
      expect(req.method, 'GET');
      expect(req.url.path, '/api/v1/bills');
      final params = req.url.queryParameters;
      expect(params['sort'], 'number_desc');
      expect(params['status'], 'completed');
      expect(params['method'], 'credit');
      expect(params['settlement_status'], 'outstanding');
      expect(params['customer_id'], 'c-9');
      expect(params['q'], 'Anita');
      expect(params['limit'], '20');
      expect(params['cursor'], '150');
      expect(params['date_from'], '2026-10-01');
      expect(params['date_to'], '2026-10-15');
    });

    test('omits unset filters and defaults limit to 50', () async {
      await repository.listBills();

      final params = recordedRequests.single.url.queryParameters;
      expect(params['limit'], '50');
      expect(params['sort'], 'number_desc');
      for (final key in [
        'status',
        'method',
        'settlement_status',
        'customer_id',
        'q',
        'cursor',
        'date_from',
        'date_to',
      ]) {
        expect(
          params.containsKey(key),
          isFalse,
          reason: '$key must be omitted',
        );
      }
    });

    test('drops blank text filters', () async {
      await repository.listBills(
        query: const BillHistoryQuery(
          status: '   ',
          customerId: '',
          search: '  ',
        ),
      );

      final params = recordedRequests.single.url.queryParameters;
      expect(params.containsKey('status'), isFalse);
      expect(params.containsKey('customer_id'), isFalse);
      expect(params.containsKey('q'), isFalse);
    });

    test('maps items and next_cursor into a BillPage', () async {
      final page = await repository.listBills();

      expect(page.items, hasLength(1));
      expect(page.items.single.id, 'bill-1');
      expect(page.items.single.number, 101);
      expect(page.nextCursor, 'cursor-xyz-123');
    });
  });

  test('renameDraft sends PATCH with If-Match and Idempotency-Key', () async {
    final updated = await repository.renameDraft(
      billId: 'bill-1',
      billVersion: 3,
      displayName: ' Renamed Bill ',
      idempotencyKey: 'idemp-rename-1',
    );

    expect(recordedRequests, hasLength(1));
    final req = recordedRequests.single;
    expect(req.method, 'PATCH');
    expect(req.url.path, '/api/v1/bills/bill-1');
    expect(req.headers['If-Match'], '3');
    expect(req.headers['Idempotency-Key'], 'idemp-rename-1');
    expect(jsonDecode(req.body), {'display_name': 'Renamed Bill'});

    expect(updated.displayName, 'Renamed Bill');
    expect(updated.version, 4);
  });

  test('checkout sends POST /checkout with If-Match, Idempotency-Key and maps expanded bill', () async {
    final checkedOut = await repository.checkout(
      billId: 'bill-1',
      billVersion: 4,
      request: const CashCheckoutRequest(
        amountTenderedPaise: 5000,
        customer: CustomerInput(
          phoneNumber: '+919876543210',
          displayName: 'Anita',
        ),
      ),
      idempotencyKey: 'idemp-checkout-1',
    );

    expect(recordedRequests, hasLength(1));
    final req = recordedRequests.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/api/v1/bills/bill-1/checkout');
    expect(req.headers['If-Match'], '4');
    expect(req.headers['Idempotency-Key'], 'idemp-checkout-1');
    expect(jsonDecode(req.body), {
      'method': 'cash',
      'amount_tendered_paise': 5000,
      'customer': {'phone_number': '+919876543210', 'display_name': 'Anita'},
    });

    expect(checkedOut.status, BillStatus.completed);
    expect(checkedOut.customer, isNotNull);
    expect(checkedOut.customer!.displayName, 'Anita');
    expect(checkedOut.settlement, isNotNull);
    expect(checkedOut.settlement!.method, SettlementMethod.cash);
    expect(checkedOut.settlement!.status, SettlementStatus.paid);
    expect(checkedOut.settlement!.amountDuePaise, 4500);
    expect(checkedOut.settlement!.amountTenderedPaise, 5000);
    expect(checkedOut.settlement!.changeDuePaise, 500);

    // Verify no request path ends with /complete
    expect(
      recordedRequests.any((r) => r.url.path.endsWith('/complete')),
      isFalse,
    );
  });

  group('updateLineQuantity', () {
    test('quantity-only edit sends PATCH without selling_option_id', () async {
      await repository.updateLineQuantity(
        billId: 'bill-1',
        billVersion: 3,
        lineId: 'line-1',
        baseQuantity: 2000,
        idempotencyKey: 'idemp-qty',
      );

      final req = recordedRequests.single;
      expect(req.method, 'PATCH');
      expect(req.url.path, '/api/v1/bills/bill-1/lines/line-1');
      expect(req.headers['If-Match'], '3');
      expect(req.headers['Idempotency-Key'], 'idemp-qty');
      expect(jsonDecode(req.body), {'base_quantity': 2000});
    });

    test(
      'option change sends one PATCH carrying the target option id',
      () async {
        final updated = await repository.updateLineQuantity(
          billId: 'bill-1',
          billVersion: 3,
          lineId: 'line-1',
          baseQuantity: 25000,
          sellingOptionId: 'opt-sack',
          idempotencyKey: 'idemp-swap',
        );

        expect(recordedRequests, hasLength(1));
        final req = recordedRequests.single;
        expect(req.method, 'PATCH');
        expect(req.url.path, '/api/v1/bills/bill-1/lines/line-1');
        expect(req.headers['Idempotency-Key'], 'idemp-swap');
        expect(jsonDecode(req.body), {
          'base_quantity': 25000,
          'selling_option_id': 'opt-sack',
        });
        expect(updated.version, 4);
      },
    );
  });

  group('RemoteBillingRepository line snapshots', () {
    test('strictly parses selling_option_kind and product_base_unit', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'id': 'bill-snap',
            'number': 200,
            'status': 'draft',
            'version': 1,
            'created_at': '2026-10-12T10:00:00Z',
            'updated_at': '2026-10-12T10:00:00Z',
            'lines': [
              {
                'id': 'line-1',
                'bill_id': 'bill-snap',
                'product_id': 'p-1',
                'product_name': 'Rice',
                'selling_option_id': 'opt-1',
                'selling_option_label': 'kg',
                'base_units_per_input_unit': 1000,
                'base_quantity': 500,
                'unit_price_paise': 5000,
                'priced_base_quantity': 1000,
                'line_total_paise': 2500,
                'created_at': '2026-10-12T10:00:00Z',
                'selling_option_kind': 'measured',
                'product_base_unit': 'gram',
              },
            ],
          }),
          200,
        );
      });

      final repo = RemoteBillingRepository(
        apiClient: ApiClient(
          config: config,
          httpClient: mockClient,
          tokenProvider: ({forceRefresh = false}) async => 'token',
          storeIdProvider: () => 'store-1',
        ),
      );

      final bill = await repo.getById('bill-snap');
      expect(bill, isNotNull);
      expect(bill!.lines.single.sellingOptionKind, SellingOptionKind.measured);
      expect(bill.lines.single.productBaseUnit, BaseUnit.gram);
    });

    test(
      'throws FormatException on missing or unknown snapshot values',
      () async {
        for (final badField in [
          {'selling_option_kind': null, 'product_base_unit': 'gram'},
          {'selling_option_kind': 'weird', 'product_base_unit': 'gram'},
          {'selling_option_kind': 'fixed', 'product_base_unit': null},
          {'selling_option_kind': 'fixed', 'product_base_unit': 'gallon'},
        ]) {
          final mockClient = MockClient((request) async {
            return http.Response(
              jsonEncode({
                'id': 'bill-snap',
                'number': 200,
                'status': 'draft',
                'version': 1,
                'created_at': '2026-10-12T10:00:00Z',
                'updated_at': '2026-10-12T10:00:00Z',
                'lines': [
                  {
                    'id': 'line-1',
                    'bill_id': 'bill-snap',
                    'product_id': 'p-1',
                    'product_name': 'Rice',
                    'selling_option_id': 'opt-1',
                    'selling_option_label': 'kg',
                    'base_units_per_input_unit': 1000,
                    'base_quantity': 500,
                    'unit_price_paise': 5000,
                    'priced_base_quantity': 1000,
                    'line_total_paise': 2500,
                    'created_at': '2026-10-12T10:00:00Z',
                    ...badField,
                  },
                ],
              }),
              200,
            );
          });

          final repo = RemoteBillingRepository(
            apiClient: ApiClient(
              config: config,
              httpClient: mockClient,
              tokenProvider: ({forceRefresh = false}) async => 'token',
              storeIdProvider: () => 'store-1',
            ),
          );

          expect(
            () => repo.getById('bill-snap'),
            throwsA(isA<FormatException>()),
          );
        }
      },
    );
  });
}
