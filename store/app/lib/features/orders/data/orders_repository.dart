import 'package:maneeo/features/orders/domain/order.dart';

abstract interface class OrdersRepository {
  Future<OrderPage> list({required List<OrderStatus> statuses, String? cursor});
  Future<Order> get(String id);
  Future<Order> accept(Order order, {required String idempotencyKey});
  Future<Order> decline(
    Order order,
    String remark, {
    required String idempotencyKey,
  });
  Future<Order> cancel(
    Order order,
    String remark, {
    required String idempotencyKey,
  });
  Future<Order> pack(
    Order order,
    List<PackLineInput> lines, {
    required String idempotencyKey,
  });
  Future<Order> handOver(Order order, {required String idempotencyKey});
  Future<Order> pay(
    Order order,
    Payment payment, {
    required String idempotencyKey,
  });
  Future<Order> returnOrder(
    Order order,
    String remark, {
    required String idempotencyKey,
  });
}
