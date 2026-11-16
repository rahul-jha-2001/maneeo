import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/features/orders/domain/order.dart';

Map<String, dynamic> orderJson() => {
  'id': 'o1',
  'number': 12,
  'status': 'out_for_delivery',
  'fulfilment': 'delivery',
  'delivery_address': '1 Main Rd',
  'payment_method': 'cash',
  'customer': {'id': 'c1', 'phone_number': '+919876543210', 'display_name': ''},
  'placed_total_paise': 5000,
  'bill_id': 'b1',
  'bill_total_paise': 4800,
  'status_reason': null,
  'version': 3,
  'created_at': '2026-11-01T10:00:00Z',
  'updated_at': '2026-11-01T11:00:00Z',
  'lines': [
    {
      'id': 'l1',
      'product_id': 'p1',
      'product_name': 'Rice',
      'selling_option_id': 's1',
      'selling_option_label': 'Loose',
      'selling_option_kind': 'measured',
      'product_base_unit': 'g',
      'base_units_per_input_unit': 1000,
      'base_quantity': 2000,
      'unit_price_paise': 2,
      'priced_base_quantity': 2000,
      'line_total_paise': 4000,
      'packed_base_quantity': 1900,
      'confirmed_by': 'scan',
      'available_base_quantity': 5000,
    },
  ],
  'events': [
    {
      'from_status': null,
      'to_status': 'placed',
      'action': 'place',
      'actor_user_id': null,
      'remark': null,
      'created_at': '2026-11-01T10:00:00Z',
    },
  ],
  'shortages': [
    {
      'product_id': 'p1',
      'product_name': 'Rice',
      'required': 10,
      'available': 4,
    },
  ],
};

void main() {
  test('parses an order with lines, events and shortages', () {
    final order = Order.fromJson(orderJson());
    expect(order.number, 12);
    expect(order.status, OrderStatus.outForDelivery);
    expect(order.customerName, '+919876543210');
    expect(order.customerPhone, '+919876543210');
    expect(order.version, 3);
    expect(order.billTotalPaise, 4800);
    expect(order.createdAt, DateTime.utc(2026, 11, 1, 10));
    expect(order.lines.single.isMeasured, isTrue);
    expect(order.lines.single.packedBaseQuantity, 1900);
    expect(order.lines.single.confirmedBy, 'scan');
    expect(order.events.single.toStatus, 'placed');
    expect(order.events.single.fromStatus, isNull);
    expect(order.shortages.single.required, 10);
    expect(order.shortages.single.available, 4);
  });

  test('status wire values map both ways', () {
    const wires = {
      'placed': OrderStatus.placed,
      'accepted': OrderStatus.accepted,
      'declined': OrderStatus.declined,
      'cancelled': OrderStatus.cancelled,
      'packed': OrderStatus.packed,
      'out_for_delivery': OrderStatus.outForDelivery,
      'ready_for_pickup': OrderStatus.readyForPickup,
      'completed': OrderStatus.completed,
      'returned': OrderStatus.returned,
    };
    expect(wires.length, OrderStatus.values.length);
    wires.forEach((wire, status) {
      expect(OrderStatus.fromWire(wire), status);
      expect(status.wire, wire);
    });
    expect(() => OrderStatus.fromWire('nope'), throwsFormatException);
  });

  test('shown total is the bill total when there is one', () {
    final json = orderJson()..['lines'] = [];
    final summary = OrderSummary.fromJson({...json, 'line_count': 2});
    expect(summary.shownTotalPaise, 4800);
    expect(summary.lineCount, 2);
    expect(summary.customerName, '+919876543210');
    final unbilled = OrderSummary.fromJson({...json, 'bill_total_paise': null});
    expect(unbilled.shownTotalPaise, 5000);
  });

  test('display name wins over phone', () {
    final json = orderJson();
    (json['customer'] as Map<String, dynamic>)['display_name'] = 'Ramesh';
    expect(Order.fromJson(json).customerName, 'Ramesh');
  });

  test('completed orders keep outstanding credit visible', () {
    final json = orderJson()
      ..['status'] = 'completed'
      ..['settlement_method'] = 'credit'
      ..['settlement_status'] = 'outstanding';
    expect(Order.fromJson(json).hasOutstandingCredit, isTrue);
    expect(
      OrderSummary.fromJson({...json, 'line_count': 1}).hasOutstandingCredit,
      isTrue,
    );
  });
}
