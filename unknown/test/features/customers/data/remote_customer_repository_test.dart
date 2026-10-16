import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/remote_customer_repository.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';

void main() {
  const config = AppConfig(apiBaseUrl: 'http://test-server:8000');
  final recordedRequests = <http.Request>[];

  late ApiClient apiClient;
  late RemoteCustomerRepository repository;

  setUp(() {
    recordedRequests.clear();
    final mockClient = MockClient((request) async {
      recordedRequests.add(request);
      final path = request.url.path;

      if (path == '/api/v1/customers' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'c-1',
                'phone_number': '+919876543210',
                'display_name': 'Anita Sharma',
                'outstanding_credit_paise': 282000,
                'outstanding_bill_count': 2,
                'overdue_credit_paise': 50000,
                'overdue_bill_count': 1,
                'last_purchase_at': '2026-10-12T14:30:00Z',
              },
              {
                'id': 'c-2',
                'phone_number': '+919000000000',
                'display_name': 'Ravi Patel',
                'outstanding_credit_paise': 0,
                'outstanding_bill_count': 0,
                'overdue_credit_paise': 0,
                'overdue_bill_count': 0,
                'last_purchase_at': null,
              },
            ],
            'next_cursor': 'cursor-xyz-123',
          }),
          200,
        );
      }

      if (path == '/api/v1/customers/c-1' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'id': 'c-1',
            'phone_number': '+919876543210',
            'display_name': 'Anita Sharma',
            'outstanding_credit_paise': 282000,
            'outstanding_bill_count': 2,
            'overdue_credit_paise': 50000,
            'overdue_bill_count': 1,
            'last_purchase_at': '2026-10-12T14:30:00Z',
          }),
          200,
        );
      }

      return http.Response(
        jsonEncode({
          'error': {
            'code': 'customer_not_found',
            'message': 'Customer not found.',
          },
        }),
        404,
      );
    });

    apiClient = ApiClient(
      config: config,
      httpClient: mockClient,
      tokenProvider: ({forceRefresh = false}) async => 'test-token',
      storeIdProvider: () => 'store-1',
    );
    repository = RemoteCustomerRepository(apiClient: apiClient);
  });

  group('listCustomers', () {
    test('sends typed filters and maps items with a next cursor', () async {
      final page = await repository.listCustomers(
        const CustomerDirectoryQuery(
          q: ' Anita ',
          creditState: CustomerCreditState.overdue,
          sort: CustomerSort.nameAsc,
          limit: 20,
          cursor: 'prev-token',
        ),
      );

      final req = recordedRequests.single;
      expect(req.method, 'GET');
      expect(req.url.path, '/api/v1/customers');
      final params = req.url.queryParameters;
      expect(params['q'], 'Anita');
      expect(params['credit_state'], 'overdue');
      expect(params['sort'], 'name_asc');
      expect(params['limit'], '20');
      expect(params['cursor'], 'prev-token');
      expect(req.headers['X-Store-ID'], 'store-1');

      expect(page.items, hasLength(2));
      final anita = page.items.first;
      expect(anita.outstandingCreditPaise, 282000);
      expect(anita.overdueCreditPaise, 50000);
      expect(anita.hasOverdue, isTrue);
      expect(anita.upcomingCreditPaise, 232000);
      expect(anita.lastPurchaseAt, DateTime.utc(2026, 10, 12, 14, 30));

      final ravi = page.items.last;
      expect(ravi.lastPurchaseAt, isNull);
      expect(ravi.hasCredit, isFalse);
      expect(ravi.hasOverdue, isFalse);
      expect(page.nextCursor, 'cursor-xyz-123');
    });

    test('omits blank filters and defaults to limit 50', () async {
      await repository.listCustomers(
        const CustomerDirectoryQuery(
          q: '   ',
          creditState: CustomerCreditState.all,
        ),
      );

      final params = recordedRequests.single.url.queryParameters;
      expect(params['limit'], '50');
      expect(params['sort'], 'outstanding_desc');
      for (final key in ['q', 'credit_state', 'cursor']) {
        expect(
          params.containsKey(key),
          isFalse,
          reason: '$key must be omitted',
        );
      }
    });

    test('maps has_credit credit state', () async {
      await repository.listCustomers(
        const CustomerDirectoryQuery(
          creditState: CustomerCreditState.hasCredit,
        ),
      );

      expect(
        recordedRequests.single.url.queryParameters['credit_state'],
        'has_credit',
      );
    });
  });

  group('getCustomerSummary', () {
    test('parses the summary payload', () async {
      final summary = await repository.getCustomerSummary('c-1');

      expect(recordedRequests.single.url.path, '/api/v1/customers/c-1');
      expect(summary.id, 'c-1');
      expect(summary.displayName, 'Anita Sharma');
      expect(summary.outstandingBillCount, 2);
      expect(summary.overdueBillCount, 1);
      expect(summary.upcomingBillCount, 1);
    });

    test('throws NotFoundException on a missing customer', () async {
      expect(
        () => repository.getCustomerSummary('missing'),
        throwsA(isA<NotFoundException>()),
      );
    });
  });
}
