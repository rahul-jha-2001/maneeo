import 'dart:typed_data';

import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/suggestions/domain/product_suggestion.dart';

abstract interface class ProductMatchRepository {
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes);
}

final class RemoteProductMatchRepository implements ProductMatchRepository {
  RemoteProductMatchRepository({
    required this.apiClient,
    this.timeout = const Duration(seconds: 8),
  });

  final ApiClient apiClient;
  final Duration timeout;

  @override
  Future<List<ProductSuggestion>> match(Uint8List jpegBytes) async {
    final json = await apiClient
        .postMultipart(
          '/api/v1/product-matches',
          fieldName: 'file',
          bytes: jpegBytes,
          filename: 'item.jpg',
        )
        .timeout(timeout);
    final matches = (json as Map<String, dynamic>)['matches'] as List<dynamic>;
    return matches
        .map((m) => ProductSuggestion.fromJson(m as Map<String, dynamic>))
        .toList();
  }
}
