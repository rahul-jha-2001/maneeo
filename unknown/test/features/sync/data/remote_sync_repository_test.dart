import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/sync/data/sync_repository.dart';
import 'package:unknown/features/sync/domain/sync_models.dart';

class _FakeApiClient extends Fake implements ApiClient {
  _FakeApiClient({required this.getHandler});

  final Future<dynamic> Function(String path) getHandler;
  final List<String> requestedPaths = [];

  @override
  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParams,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) {
    requestedPaths.add(path);
    return getHandler(path);
  }
}

void main() {
  const storeId = 'store-1';

  group('RemoteSyncRepository', () {
    test(
      'getManifest requests the manifest path and maps the response',
      () async {
        final client = _FakeApiClient(
          getHandler: (_) async => {
            'store_id': storeId,
            'catalog_revision': 42,
            'stock_revision': 193,
            'embedding_revision': 7,
            'embedding_model': {
              'id': 'dinov2-small-onnx-v1',
              'dimension': 384,
              'encoding': 'float32_le_base64',
            },
            'generated_at': '2026-10-17T10:30:00Z',
          },
        );

        final manifest = await RemoteSyncRepository(client)
            .getManifest(expectedStoreId: storeId);

        expect(client.requestedPaths, ['/api/v1/sync/manifest']);
        expect(manifest.catalogRevision, 42);
        expect(manifest.embeddingModel.dimension, 384);
        expect(manifest.generatedAt.isUtc, isTrue);
      },
    );

    test('getCatalog requests the catalog path and maps products', () async {
      final client = _FakeApiClient(
        getHandler: (_) async => {
          'store_id': storeId,
          'revision': 43,
          'products': [
            {
              'id': 'prod-1',
              'name': 'Rice',
              'barcode': '8901234567890',
              'category': 'Staples',
              'hsn_code': '10063020',
              'cost_price_paise': 120000,
              'cost_basis_base_quantity': 25000,
              'default_selling_price_paise': 140000,
              'base_unit': 'gram',
              'low_stock_threshold': 5000,
              'version': 8,
              'is_active': true,
              'deactivated_at': null,
              'primary_image_id': null,
              'image_count': 0,
              'created_at': '2026-10-01T09:00:00Z',
              'updated_at': '2026-10-12T12:00:00Z',
              'selling_options': [
                {
                  'id': 'opt-1',
                  'label': 'Loose per kg',
                  'kind': 'measured',
                  'base_units_per_input_unit': 1000,
                  'price_paise': 6000,
                  'priced_base_quantity': 1000,
                  'sort_order': 0,
                  'version': 3,
                  'is_active': true,
                  'barcode': null,
                },
              ],
            },
          ],
        },
      );

      final catalog = await RemoteSyncRepository(client)
          .getCatalog(expectedStoreId: storeId);

      expect(client.requestedPaths, ['/api/v1/sync/catalog']);
      expect(catalog.revision, 43);
      expect(catalog.products.single.id, 'prod-1');
      expect(catalog.products.single.version, 8);
      expect(catalog.products.single.hsnCode, '10063020');
      expect(catalog.products.single.sellingOptions.single.version, 3);
    });

    test('getStock requests the stock path and maps items', () async {
      final client = _FakeApiClient(
        getHandler: (_) async => {
          'store_id': storeId,
          'revision': 194,
          'items': [
            {
              'product_id': 'prod-1',
              'stock_base_quantity': 17500,
              'product_version': 9,
              'updated_at': '2026-10-17T10:00:00Z',
            },
          ],
        },
      );

      final stock = await RemoteSyncRepository(client)
          .getStock(expectedStoreId: storeId);

      expect(client.requestedPaths, ['/api/v1/sync/stock']);
      expect(stock.revision, 194);
      expect(stock.items.single.productVersion, 9);
      expect(stock.items.single.stockBaseQuantity, 17500);
    });

    test('getEmbeddings decodes vectors and enforces dimension', () async {
      final bytes = Uint8List.fromList([10, 20, 30, 40, 50, 60, 70, 80]);
      final client = _FakeApiClient(
        getHandler: (_) async => {
          'store_id': storeId,
          'revision': 8,
          'model_id': 'dinov2-small-onnx-v1',
          'dimension': 2,
          'encoding': 'float32_le_base64',
          'items': [
            {
              'image_id': 'img-1',
              'product_id': 'prod-1',
              'vector': base64Encode(bytes),
            },
          ],
        },
      );

      final embeddings = await RemoteSyncRepository(client)
          .getEmbeddings(expectedStoreId: storeId, expectedDimension: 2);

      expect(client.requestedPaths, ['/api/v1/sync/embeddings']);
      expect(embeddings.items.single.vectorBytes, bytes);
      expect(embeddings.encoding, EmbeddingEncoding.float32LeBase64);
    });

    test('every getter rejects a snapshot for another store', () async {
      final client = _FakeApiClient(
        getHandler: (_) async => {
          'store_id': 'other-store',
          'revision': 1,
          'catalog_revision': 1,
          'stock_revision': 1,
          'embedding_revision': 1,
          'embedding_model': {
            'id': 'model',
            'dimension': 2,
            'encoding': 'float32_le_base64',
          },
          'generated_at': '2026-10-17T10:30:00Z',
          'products': const [],
          'items': const [],
          'model_id': 'model',
          'dimension': 2,
          'encoding': 'float32_le_base64',
        },
      );
      final repository = RemoteSyncRepository(client);

      await expectLater(
        repository.getManifest(expectedStoreId: storeId),
        throwsA(isA<SyncPayloadException>()),
      );
      await expectLater(
        repository.getCatalog(expectedStoreId: storeId),
        throwsA(isA<SyncPayloadException>()),
      );
      await expectLater(
        repository.getStock(expectedStoreId: storeId),
        throwsA(isA<SyncPayloadException>()),
      );
      await expectLater(
        repository.getEmbeddings(expectedStoreId: storeId),
        throwsA(isA<SyncPayloadException>()),
      );
    });

    test('rejects a non-object response body', () async {
      final client = _FakeApiClient(getHandler: (_) async => 'not json');

      await expectLater(
        RemoteSyncRepository(client).getCatalog(expectedStoreId: storeId),
        throwsA(isA<SyncPayloadException>()),
      );
    });
  });
}
