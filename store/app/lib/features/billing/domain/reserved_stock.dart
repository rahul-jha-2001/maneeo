/// Stock on hand and the part of it held for accepted orders.
final class ProductStockLevel {
  const ProductStockLevel({required this.stock, required this.committed});

  final int stock;
  final int committed;
}

/// True when billing [billQuantity] would eat into stock kept for orders.
///
/// A warning only: the counter may still sell it.
bool reservedForOrders(int stock, int committed, int billQuantity) =>
    stock - committed - billQuantity < 0 && committed > 0;
