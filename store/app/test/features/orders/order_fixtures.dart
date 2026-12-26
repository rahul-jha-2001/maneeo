import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/orders/data/orders_repository.dart';
import 'package:maneeo/features/orders/domain/order.dart';

Order makeOrder({
  String id = 'o1',
  int number = 7,
  OrderStatus status = OrderStatus.placed,
  String fulfilment = 'pickup',
  int version = 1,
  List<Shortage> shortages = const [],
  List<OrderEvent> events = const [],
  List<OrderLine>? lines,
  int? billTotalPaise,
  String? settlementMethod,
  String? settlementStatus,
}) => Order(
  id: id,
  number: number,
  status: status,
  fulfilment: fulfilment,
  deliveryAddress: fulfilment == 'delivery' ? '12 Park Road' : null,
  paymentMethod: 'cash',
  customerId: 'c1',
  customerName: 'Anita',
  customerPhone: '+919876543210',
  placedTotalPaise: 5000,
  billId: null,
  billTotalPaise: billTotalPaise,
  settlementMethod: settlementMethod,
  settlementStatus: settlementStatus,
  statusReason: null,
  version: version,
  createdAt: DateTime.utc(2026, 11, 1),
  updatedAt: DateTime.utc(2026, 11, 1),
  lines:
      lines ??
      const [
        OrderLine(
          id: 'l1',
          productId: 'p1',
          productName: 'Atta',
          sellingOptionId: 'so1',
          sellingOptionLabel: '1 kg',
          sellingOptionKind: 'fixed',
          productBaseUnit: 'g',
          baseUnitsPerInputUnit: 1000,
          baseQuantity: 2000,
          unitPricePaise: 2500,
          pricedBaseQuantity: 1000,
          lineTotalPaise: 5000,
          packedBaseQuantity: null,
          confirmedBy: null,
          availableBaseQuantity: 10000,
        ),
      ],
  events: events,
  shortages: shortages,
);

class DetailFakeRepository implements OrdersRepository {
  Order order = makeOrder();
  final keys = <String>[];
  final remarks = <String?>[];
  int getCalls = 0;
  Object? failNextAction;
  Object? failNextGet;

  Future<Order> _act(String key, String? remark, Order next) async {
    keys.add(key);
    remarks.add(remark);
    final failure = failNextAction;
    if (failure != null) {
      failNextAction = null;
      throw failure;
    }
    order = next;
    return next;
  }

  Order _to(Order o, OrderStatus s) => makeOrder(
    id: o.id,
    number: o.number,
    status: s,
    fulfilment: o.fulfilment,
    version: o.version + 1,
  );

  @override
  Future<OrderPage> list({
    required List<OrderStatus> statuses,
    String? cursor,
  }) async => const OrderPage(items: []);

  @override
  Future<Order> get(String id) async {
    getCalls++;
    final failure = failNextGet;
    if (failure != null) {
      failNextGet = null;
      throw failure;
    }
    return order;
  }

  @override
  Future<Order> accept(Order o, {required String idempotencyKey}) =>
      _act(idempotencyKey, null, _to(o, OrderStatus.accepted));

  @override
  Future<Order> decline(
    Order o,
    String remark, {
    required String idempotencyKey,
  }) => _act(idempotencyKey, remark, _to(o, OrderStatus.declined));

  @override
  Future<Order> cancel(
    Order o,
    String remark, {
    required String idempotencyKey,
  }) => _act(idempotencyKey, remark, _to(o, OrderStatus.cancelled));

  List<PackLineInput>? packed;

  @override
  Future<Order> pack(
    Order o,
    List<PackLineInput> lines, {
    required String idempotencyKey,
  }) {
    packed = lines;
    return _act(idempotencyKey, null, _to(o, OrderStatus.packed));
  }

  @override
  Future<Order> handOver(Order o, {required String idempotencyKey}) => _act(
    idempotencyKey,
    null,
    _to(
      o,
      o.fulfilment == 'delivery'
          ? OrderStatus.outForDelivery
          : OrderStatus.readyForPickup,
    ),
  );

  Payment? paid;

  @override
  Future<Order> pay(
    Order o,
    Payment payment, {
    required String idempotencyKey,
  }) {
    paid = payment;
    return _act(idempotencyKey, null, _to(o, OrderStatus.completed));
  }

  @override
  Future<Order> returnOrder(
    Order o,
    String remark, {
    required String idempotencyKey,
  }) => _act(idempotencyKey, remark, _to(o, OrderStatus.returned));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeOrderSession extends SessionController {
  FakeOrderSession(this.permissions);
  final Set<String> permissions;

  @override
  SessionState build() => SessionReady(
    user: UserProfile(
      id: 'u-1',
      firebaseUid: 'fb-1',
      phoneNumber: '+919977636633',
      displayName: 'Manager',
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
    selectedStore: StoreMembershipSummary(
      storeId: 's1',
      storeName: 'Shop',
      isOwner: false,
      roles: const {},
      permissions: permissions,
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: DateTime(2026),
    ),
    allStores: const [],
  );
}
