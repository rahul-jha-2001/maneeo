import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/orders/application/order_list_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/domain/order_actions.dart';
import 'package:uuid/uuid.dart';

/// Notice key shown after a version conflict reloaded the order.
const ordersChangedReloadNotice = 'ordersChangedReload';

class OrderDetailState {
  const OrderDetailState({
    this.order,
    this.busy = false,
    this.error,
    this.notice,
  });

  final Order? order;
  final bool busy;
  final Object? error;

  /// A localization key (currently only [ordersChangedReloadNotice]).
  final String? notice;
}

/// One order's detail and the actions on it.
class OrderDetailController extends Notifier<OrderDetailState> {
  OrderDetailController(this.orderId);

  final String orderId;

  /// One idempotency key per (action, order version), kept until that action
  /// succeeds so a retry after a dropped response replays the same request.
  final _keys = <String, String>{};
  final _uuid = const Uuid();

  @override
  OrderDetailState build() {
    ref.watch(selectedStoreIdProvider);
    return const OrderDetailState();
  }

  Future<void> load() async {
    state = OrderDetailState(order: state.order, busy: true);
    try {
      final order = await ref.read(ordersRepositoryProvider).get(orderId);
      state = OrderDetailState(order: order);
    } catch (error) {
      state = OrderDetailState(order: state.order, error: error);
    }
  }

  Future<void> run(
    OrderAction action, {
    String? remark,
    List<PackLineInput>? lines,
    Payment? payment,
  }) async {
    final order = state.order;
    if (order == null || state.busy) return;
    final keyId =
        '${action.name}:${order.version}:${_body(remark, lines, payment)}';
    final key = _keys.putIfAbsent(keyId, _uuid.v4);
    state = OrderDetailState(order: order, busy: true);
    final repo = ref.read(ordersRepositoryProvider);
    try {
      final updated = switch (action) {
        OrderAction.accept => await repo.accept(order, idempotencyKey: key),
        OrderAction.decline => await repo.decline(
          order,
          _required(remark),
          idempotencyKey: key,
        ),
        OrderAction.cancel => await repo.cancel(
          order,
          _required(remark),
          idempotencyKey: key,
        ),
        OrderAction.pack => await repo.pack(
          order,
          _required(lines),
          idempotencyKey: key,
        ),
        OrderAction.handOver => await repo.handOver(order, idempotencyKey: key),
        OrderAction.pay => await repo.pay(
          order,
          _required(payment),
          idempotencyKey: key,
        ),
        OrderAction.returnOrder => await repo.returnOrder(
          order,
          _required(remark),
          idempotencyKey: key,
        ),
      };
      _keys.remove(keyId);
      state = OrderDetailState(order: updated);
      ref.read(orderListControllerProvider.notifier).refresh();
    } on VersionConflictException {
      _keys.remove(keyId);
      await load();
      state = OrderDetailState(
        order: state.order,
        error: state.error,
        notice: ordersChangedReloadNotice,
      );
    } catch (error) {
      if (_serverStateMayDiffer(error)) {
        // The server refused for a reason a retry cannot fix (invalid
        // transition, permission change, ...): drop the key, show fresh state.
        _keys.remove(keyId);
        await load();
        state = OrderDetailState(order: state.order, error: error);
      } else {
        // Network or timeout: keep the key so a retry replays safely.
        state = OrderDetailState(order: order, error: error);
      }
    }
  }

  static bool _serverStateMayDiffer(Object error) =>
      error is ConflictException ||
      error is IdempotencyConflictException ||
      error is PermissionDeniedException ||
      error is StoreAccessDeniedException ||
      error is NotFoundException;

  /// What the request carries, so a retry with different input gets a new key.
  static String _body(
    String? remark,
    List<PackLineInput>? lines,
    Payment? payment,
  ) {
    final lineSig = lines
        ?.map(
          (l) => '${l.orderLineId}/${l.packedBaseQuantity}/${l.confirmedBy}',
        )
        .join(',');
    final paymentSig = switch (payment) {
      CashPayment(:final amountTenderedPaise) => 'cash/$amountTenderedPaise',
      UpiPayment(:final reference) => 'upi/$reference',
      CreditPayment() => 'credit',
      null => null,
    };
    return '${remark ?? ''}|${lineSig ?? ''}|${paymentSig ?? ''}';
  }

  T _required<T>(T? value) {
    if (value == null) throw ArgumentError('missing input for the action');
    return value;
  }
}

final orderDetailControllerProvider =
    NotifierProvider.family<OrderDetailController, OrderDetailState, String>(
      OrderDetailController.new,
    );
