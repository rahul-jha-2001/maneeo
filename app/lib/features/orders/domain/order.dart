enum OrderStatus {
  placed('placed'),
  accepted('accepted'),
  declined('declined'),
  cancelled('cancelled'),
  packed('packed'),
  outForDelivery('out_for_delivery'),
  readyForPickup('ready_for_pickup'),
  completed('completed'),
  returned('returned');

  const OrderStatus(this.wire);

  final String wire;

  static OrderStatus fromWire(String value) {
    for (final status in values) {
      if (status.wire == value) return status;
    }
    throw FormatException('Unknown order status: $value');
  }
}

String _customerName(Map<String, dynamic> customer) {
  final name = (customer['display_name'] as String?) ?? '';
  return name.isNotEmpty ? name : customer['phone_number'] as String;
}

class OrderSummary {
  const OrderSummary({
    required this.id,
    required this.number,
    required this.status,
    required this.fulfilment,
    required this.customerName,
    required this.customerPhone,
    required this.placedTotalPaise,
    required this.billTotalPaise,
    this.settlementMethod,
    this.settlementStatus,
    required this.version,
    required this.createdAt,
    required this.lineCount,
  });

  factory OrderSummary.fromJson(Map<String, dynamic> json) {
    final customer = json['customer'] as Map<String, dynamic>;
    return OrderSummary(
      id: json['id'] as String,
      number: json['number'] as int,
      status: OrderStatus.fromWire(json['status'] as String),
      fulfilment: json['fulfilment'] as String,
      customerName: _customerName(customer),
      customerPhone: customer['phone_number'] as String,
      placedTotalPaise: json['placed_total_paise'] as int,
      billTotalPaise: json['bill_total_paise'] as int?,
      settlementMethod: json['settlement_method'] as String?,
      settlementStatus: json['settlement_status'] as String?,
      version: json['version'] as int,
      createdAt: DateTime.parse(json['created_at'] as String),
      lineCount: (json['line_count'] as int?) ?? 0,
    );
  }

  final String id;
  final int number;
  final OrderStatus status;
  final String fulfilment;
  final String customerName;
  final String customerPhone;
  final int placedTotalPaise;
  final int? billTotalPaise;
  final String? settlementMethod;
  final String? settlementStatus;
  final int version;
  final DateTime createdAt;
  final int lineCount;

  int get shownTotalPaise => billTotalPaise ?? placedTotalPaise;
  bool get hasOutstandingCredit =>
      settlementMethod == 'credit' && settlementStatus == 'outstanding';
}

class OrderLine {
  const OrderLine({
    required this.id,
    required this.productId,
    required this.productName,
    required this.sellingOptionId,
    required this.sellingOptionLabel,
    required this.sellingOptionKind,
    required this.productBaseUnit,
    required this.baseUnitsPerInputUnit,
    required this.baseQuantity,
    required this.unitPricePaise,
    required this.pricedBaseQuantity,
    required this.lineTotalPaise,
    required this.packedBaseQuantity,
    required this.confirmedBy,
    required this.availableBaseQuantity,
  });

  factory OrderLine.fromJson(Map<String, dynamic> json) => OrderLine(
    id: json['id'] as String,
    productId: json['product_id'] as String,
    productName: json['product_name'] as String,
    sellingOptionId: json['selling_option_id'] as String,
    sellingOptionLabel: json['selling_option_label'] as String,
    sellingOptionKind: json['selling_option_kind'] as String,
    productBaseUnit: json['product_base_unit'] as String,
    baseUnitsPerInputUnit: json['base_units_per_input_unit'] as int,
    baseQuantity: json['base_quantity'] as int,
    unitPricePaise: json['unit_price_paise'] as int,
    pricedBaseQuantity: json['priced_base_quantity'] as int,
    lineTotalPaise: json['line_total_paise'] as int,
    packedBaseQuantity: json['packed_base_quantity'] as int?,
    confirmedBy: json['confirmed_by'] as String?,
    availableBaseQuantity: (json['available_base_quantity'] as int?) ?? 0,
  );

  final String id;
  final String productId;
  final String productName;
  final String sellingOptionId;
  final String sellingOptionLabel;
  final String sellingOptionKind;
  final String productBaseUnit;
  final int baseUnitsPerInputUnit;
  final int baseQuantity;
  final int unitPricePaise;
  final int pricedBaseQuantity;
  final int lineTotalPaise;
  final int? packedBaseQuantity;
  final String? confirmedBy;
  final int availableBaseQuantity;

  bool get isMeasured => sellingOptionKind == 'measured';
}

class OrderEvent {
  const OrderEvent({
    required this.fromStatus,
    required this.toStatus,
    required this.action,
    required this.actorUserId,
    this.actorName,
    required this.remark,
    required this.createdAt,
  });

  factory OrderEvent.fromJson(Map<String, dynamic> json) => OrderEvent(
    fromStatus: json['from_status'] as String?,
    toStatus: json['to_status'] as String,
    action: json['action'] as String,
    actorUserId: json['actor_user_id'] as String?,
    actorName: json['actor_name'] as String?,
    remark: json['remark'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  final String? fromStatus;
  final String toStatus;
  final String action;
  final String? actorUserId;
  final String? actorName;
  final String? remark;
  final DateTime createdAt;
}

class Shortage {
  const Shortage({
    required this.productId,
    required this.productName,
    required this.required,
    required this.available,
  });

  factory Shortage.fromJson(Map<String, dynamic> json) => Shortage(
    productId: json['product_id'] as String,
    productName: json['product_name'] as String,
    required: json['required'] as int,
    available: json['available'] as int,
  );

  final String productId;
  final String productName;
  final int required;
  final int available;
}

class Order {
  const Order({
    required this.id,
    required this.number,
    required this.status,
    required this.fulfilment,
    required this.deliveryAddress,
    required this.paymentMethod,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.placedTotalPaise,
    required this.billId,
    required this.billTotalPaise,
    this.settlementMethod,
    this.settlementStatus,
    required this.statusReason,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
    required this.lines,
    required this.events,
    required this.shortages,
  });

  factory Order.fromJson(Map<String, dynamic> json) {
    final customer = json['customer'] as Map<String, dynamic>;
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) =>
        ((json[key] as List<dynamic>?) ?? const [])
            .map((e) => parse(e as Map<String, dynamic>))
            .toList(growable: false);
    return Order(
      id: json['id'] as String,
      number: json['number'] as int,
      status: OrderStatus.fromWire(json['status'] as String),
      fulfilment: json['fulfilment'] as String,
      deliveryAddress: json['delivery_address'] as String?,
      paymentMethod: json['payment_method'] as String,
      customerId: customer['id'] as String,
      customerName: _customerName(customer),
      customerPhone: customer['phone_number'] as String,
      placedTotalPaise: json['placed_total_paise'] as int,
      billId: json['bill_id'] as String?,
      billTotalPaise: json['bill_total_paise'] as int?,
      settlementMethod: json['settlement_method'] as String?,
      settlementStatus: json['settlement_status'] as String?,
      statusReason: json['status_reason'] as String?,
      version: json['version'] as int,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      lines: list('lines', OrderLine.fromJson),
      events: list('events', OrderEvent.fromJson),
      shortages: list('shortages', Shortage.fromJson),
    );
  }

  final String id;
  final int number;
  final OrderStatus status;
  final String fulfilment;
  final String? deliveryAddress;
  final String paymentMethod;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final int placedTotalPaise;
  final String? billId;
  final int? billTotalPaise;
  final String? settlementMethod;
  final String? settlementStatus;
  final String? statusReason;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<OrderLine> lines;
  final List<OrderEvent> events;
  final List<Shortage> shortages;

  int get shownTotalPaise => billTotalPaise ?? placedTotalPaise;
  bool get hasOutstandingCredit =>
      settlementMethod == 'credit' && settlementStatus == 'outstanding';
}

class OrderPage {
  const OrderPage({required this.items, this.nextCursor});

  final List<OrderSummary> items;
  final String? nextCursor;
}

class PackLineInput {
  const PackLineInput({
    required this.orderLineId,
    required this.packedBaseQuantity,
    this.confirmedBy,
  });

  final String orderLineId;
  final int packedBaseQuantity;

  /// "scan" | "photo" | "manual" | null
  final String? confirmedBy;
}

sealed class Payment {
  const Payment();
}

class CashPayment extends Payment {
  const CashPayment({required this.amountTenderedPaise});

  final int amountTenderedPaise;
}

class UpiPayment extends Payment {
  const UpiPayment({required this.reference});

  final String reference;
}

/// Records the entire order total against the order's existing customer.
class CreditPayment extends Payment {
  const CreditPayment({this.dueDate, this.note});

  final DateTime? dueDate;
  final String? note;
}
