final class ProductSuggestion {
  const ProductSuggestion({
    required this.productId,
    required this.name,
    required this.score,
    this.primaryImageId,
  });

  final String productId;
  final String name;
  final String? primaryImageId;
  final double score;

  factory ProductSuggestion.fromJson(Map<String, dynamic> json) {
    return ProductSuggestion(
      productId: json['product_id'] as String,
      name: json['name'] as String,
      primaryImageId: json['primary_image_id'] as String?,
      score: (json['score'] as num).toDouble(),
    );
  }
}
