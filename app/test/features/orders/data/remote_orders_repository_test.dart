import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maneeo/core/config/app_config.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/features/orders/data/remote_orders_repository.dart';
import 'package:maneeo/features/orders/domain/order.dart';

import '../domain/order_test.dart' show orderJson;

void main() {
  const config = AppConfig(apiBaseUrl: 'http://test-server:8000');
  late List<http.Request> requests;

  RemoteOrdersRepository build(http.Response Function(http.Request) handler) {
    requests = [];
    final client = MockClient((request) async {
      requests.add(request);
      return handler(request);
    });
    return RemoteOrdersRepository(
      apiClient: ApiClient(
        config: config,
        httpClient: client,
        tokenProvider: ({forceRefresh = false}) async => 'token',
        storeIdProvider: () => 'store-1',
      ),
    );
  }

  http.Response ok(http.Request _) =>
      http.Response(jsonEncode(orderJson()), 200);
  final order = Order.fromJson(orderJson());

  test('list sends every status and the cursor', () async {
    final repo = build(
      (_) => http.Response(
        jsonEncode({
          'items': [
            {...orderJson(), 'line_count': 1},
          ],
          'next_cursor': 'c2',
        }),
        200,
      ),
    );
    final page = await repo.list(
      statuses: [OrderStatus.placed, OrderStatus.accepted],
      cursor: 'c1',
    );
    expect(requests.single.url.path, '/api/v1/orders');
    expect(requests.single.url.queryParametersAll['status'], [
      'placed',
      'accepted',
    ]);
    expect(requests.single.url.queryParameters['cursor'], 'c1');
    expect(page.items.single.lineCount, 1);
    expect(page.nextCursor, 'c2');
  });

  test('accept posts with If-Match and Idempotency-Key', () async {
    final repo = build(ok);
    final result = await repo.accept(order, idempotencyKey: 'k1');
    final r = requests.single;
    expect(r.method, 'POST');
    expect(r.url.path, '/api/v1/orders/o1/accept');
    expect(r.headers['If-Match'], '3');
    expect(r.headers['Idempotency-Key'], 'k1');
    expect(result.id, 'o1');
  });

  test('remark actions post the remark to their own path', () async {
    final repo = build(ok);
    await repo.decline(order, 'no stock', idempotencyKey: 'k');
    await repo.cancel(order, 'asked', idempotencyKey: 'k');
    await repo.returnOrder(order, 'wrong', idempotencyKey: 'k');
    await repo.handOver(order, idempotencyKey: 'k');
    expect(requests.map((r) => r.url.path), [
      '/api/v1/orders/o1/decline',
      '/api/v1/orders/o1/cancel',
      '/api/v1/orders/o1/return',
      '/api/v1/orders/o1/hand-over',
    ]);
    expect(jsonDecode(requests[0].body), {'remark': 'no stock'});
    expect(jsonDecode(requests[2].body), {'remark': 'wrong'});
  });

  test('pack sends one entry per line', () async {
    final repo = build(ok);
    await repo.pack(order, const [
      PackLineInput(
        orderLineId: 'l1',
        packedBaseQuantity: 1900,
        confirmedBy: 'scan',
      ),
      PackLineInput(orderLineId: 'l2', packedBaseQuantity: 0),
    ], idempotencyKey: 'k1');
    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(requests.single.url.path, '/api/v1/orders/o1/pack');
    expect((body['lines'] as List).length, 2);
    expect(body['lines'][0], {
      'order_line_id': 'l1',
      'packed_base_quantity': 1900,
      'confirmed_by': 'scan',
    });
    expect(body['lines'][1]['confirmed_by'], isNull);
  });

  test('pay sends cash, upi and full-credit bodies', () async {
    final repo = build(ok);
    await repo.pay(
      order,
      const CashPayment(amountTenderedPaise: 5000),
      idempotencyKey: 'k1',
    );
    await repo.pay(
      order,
      const UpiPayment(reference: 'UTR1'),
      idempotencyKey: 'k2',
    );
    await repo.pay(order, const CreditPayment(), idempotencyKey: 'k3');
    expect(requests[0].url.path, '/api/v1/orders/o1/pay');
    expect(jsonDecode(requests[0].body), {
      'method': 'cash',
      'amount_tendered_paise': 5000,
    });
    expect(jsonDecode(requests[1].body), {
      'method': 'upi',
      'upi_reference': 'UTR1',
    });
    expect(jsonDecode(requests[2].body), {'method': 'credit'});
  });

  test('get reads one order', () async {
    final repo = build(ok);
    final result = await repo.get('o1');
    expect(requests.single.url.path, '/api/v1/orders/o1');
    expect(result.lines.length, 1);
  });

  test('version_conflict surfaces as VersionConflictException', () async {
    final repo = build(
      (_) => http.Response(
        jsonEncode({
          'error': {'code': 'version_conflict', 'message': 'stale'},
        }),
        409,
      ),
    );
    expect(
      repo.accept(order, idempotencyKey: 'k1'),
      throwsA(isA<VersionConflictException>()),
    );
  });
}
