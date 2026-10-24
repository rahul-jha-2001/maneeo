final class ProductImageInfo {
  const ProductImageInfo({
    required this.id,
    required this.productId,
    required this.position,
  });

  final String id;
  final String productId;
  final int position;

  factory ProductImageInfo.fromJson(Map<String, dynamic> json) {
    return ProductImageInfo(
      id: json['id'] as String,
      productId: json['product_id'] as String,
      position: json['position'] as int,
    );
  }
}
