import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/features/orders/data/orders_repository.dart';
import 'package:maneeo/features/orders/domain/order.dart';

class RemoteOrdersRepository implements OrdersRepository {
  RemoteOrdersRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<OrderPage> list({
    required List<OrderStatus> statuses,
    String? cursor,
  }) async {
    final response = await apiClient.get(
      '/api/v1/orders',
      queryParams: {
        'status': [for (final s in statuses) s.wire],
        'limit': '50',
        'cursor': ?cursor,
      },
    );
    final map = response as Map<String, dynamic>;
    final items = (map['items'] as List<dynamic>? ?? const [])
        .map((e) => OrderSummary.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    return OrderPage(items: items, nextCursor: map['next_cursor'] as String?);
  }

  @override
  Future<Order> get(String id) async {
    final response = await apiClient.get('/api/v1/orders/$id');
    return Order.fromJson(response as Map<String, dynamic>);
  }

  Future<Order> _act(
    Order order,
    String action,
    String idempotencyKey, [
    Map<String, dynamic>? body,
  ]) async {
    final response = await apiClient.post(
      '/api/v1/orders/${order.id}/$action',
      body: body,
      ifMatch: order.version,
      idempotencyKey: idempotencyKey,
    );
    return Order.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Order> accept(Order order, {required String idempotencyKey}) =>
      _act(order, 'accept', idempotencyKey);

  @override
  Future<Order> decline(
    Order order,
    String remark, {
    required String idempotencyKey,
  }) => _act(order, 'decline', idempotencyKey, {'remark': remark});

  @override
  Future<Order> cancel(
    Order order,
    String remark, {
    required String idempotencyKey,
  }) => _act(order, 'cancel', idempotencyKey, {'remark': remark});

  @override
  Future<Order> pack(
    Order order,
    List<PackLineInput> lines, {
    required String idempotencyKey,
  }) => _act(order, 'pack', idempotencyKey, {
    'lines': [
      for (final l in lines)
        {
          'order_line_id': l.orderLineId,
          'packed_base_quantity': l.packedBaseQuantity,
          'confirmed_by': l.confirmedBy,
        },
    ],
  });

  @override
  Future<Order> handOver(Order order, {required String idempotencyKey}) =>
      _act(order, 'hand-over', idempotencyKey);

  @override
  Future<Order> pay(
    Order order,
    Payment payment, {
    required String idempotencyKey,
  }) => _act(order, 'pay', idempotencyKey, switch (payment) {
    CashPayment(:final amountTenderedPaise) => {
      'method': 'cash',
      'amount_tendered_paise': amountTenderedPaise,
    },
    UpiPayment(:final reference) => {
      'method': 'upi',
      'upi_reference': reference,
    },
    CreditPayment(:final dueDate, :final note) => {
      'method': 'credit',
      if (dueDate != null)
        'credit_due_date':
            '${dueDate.year.toString().padLeft(4, '0')}-${dueDate.month.toString().padLeft(2, '0')}-${dueDate.day.toString().padLeft(2, '0')}',
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    },
  });

  @override
  Future<Order> returnOrder(
    Order order,
    String remark, {
    required String idempotencyKey,
  }) => _act(order, 'return', idempotencyKey, {'remark': remark});
}
