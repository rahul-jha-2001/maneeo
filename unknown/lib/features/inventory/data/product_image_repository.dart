import 'dart:typed_data';

import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/inventory/domain/product_image.dart';

abstract interface class ProductImageRepository {
  Future<List<ProductImageInfo>> list(String productId);
  Future<ProductImageInfo> upload(String productId, Uint8List jpegBytes);
  Future<Uint8List> fetch(
    String productId,
    String imageId, {
    bool thumbnail = true,
  });
  Future<List<ProductImageInfo>> reorder(
    String productId,
    List<String> orderedIds,
  );
  Future<void> delete(String productId, String imageId);
}

final class RemoteProductImageRepository implements ProductImageRepository {
  RemoteProductImageRepository({required this.apiClient});

  final ApiClient apiClient;

  String _base(String productId) => '/api/v1/products/$productId/images';

  List<ProductImageInfo> _items(dynamic json) {
    final items = (json as Map<String, dynamic>)['items'] as List<dynamic>;
    return items
        .map((e) => ProductImageInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<ProductImageInfo>> list(String productId) async =>
      _items(await apiClient.get(_base(productId)));

  @override
  Future<ProductImageInfo> upload(String productId, Uint8List jpegBytes) async {
    final json = await apiClient.postMultipart(
      _base(productId),
      fieldName: 'file',
      bytes: jpegBytes,
      filename: 'photo.jpg',
    );
    return ProductImageInfo.fromJson(json as Map<String, dynamic>);
  }

  @override
  Future<Uint8List> fetch(
    String productId,
    String imageId, {
    bool thumbnail = true,
  }) {
    return apiClient.getBytes(
      '${_base(productId)}/$imageId',
      queryParams: {'size': thumbnail ? 'thumb' : 'full'},
    );
  }

  @override
  Future<List<ProductImageInfo>> reorder(
    String productId,
    List<String> orderedIds,
  ) async => _items(
    await apiClient.put(
      '${_base(productId)}/order',
      body: {'image_ids': orderedIds},
    ),
  );

  @override
  Future<void> delete(String productId, String imageId) async {
    await apiClient.delete('${_base(productId)}/$imageId');
  }
}
