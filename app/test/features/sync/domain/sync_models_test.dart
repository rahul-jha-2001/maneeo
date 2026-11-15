import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/sync/domain/sync_models.dart';

Map<String, dynamic> manifestJson({
  String storeId = 'store-1',
  int catalogRevision = 42,
  int stockRevision = 193,
  int embeddingRevision = 7,
  String modelId = 'dinov2-small-onnx-v1',
  int dimension = 384,
  String encoding = 'float32_le_base64',
  String generatedAt = '2026-10-17T10:30:00Z',
}) => {
  'store_id': storeId,
  'catalog_revision': catalogRevision,
  'stock_revision': stockRevision,
  'embedding_revision': embeddingRevision,
  'embedding_model': {
    'id': modelId,
    'dimension': dimension,
    'encoding': encoding,
  },
  'generated_at': generatedAt,
};

Map<String, dynamic> catalogOptionJson({
  String id = 'opt-1',
  String label = 'Loose per kg',
  String kind = 'measured',
  int baseUnitsPerInputUnit = 1000,
  int pricePaise = 6000,
  int pricedBaseQuantity = 1000,
  int sortOrder = 0,
  int version = 3,
  bool isActive = true,
  String? barcode,
}) => {
  'id': id,
  'label': label,
  'kind': kind,
  'base_units_per_input_unit': baseUnitsPerInputUnit,
  'price_paise': pricePaise,
  'priced_base_quantity': pricedBaseQuantity,
  'sort_order': sortOrder,
  'version': version,
  'is_active': isActive,
  'barcode': barcode,
};

Map<String, dynamic> catalogProductJson({
  String id = 'prod-1',
  String name = 'Rice',
  String? barcode = '8901234567890',
  String? category = 'Staples',
  int costPricePaise = 120000,
  int? costBasisBaseQuantity = 25000,
  int defaultSellingPricePaise = 140000,
  String baseUnit = 'gram',
  int? lowStockThreshold = 5000,
  int version = 8,
  bool isActive = true,
  String? deactivatedAt,
  String? primaryImageId,
  int imageCount = 2,
  String createdAt = '2026-10-01T09:00:00Z',
  String updatedAt = '2026-10-12T12:00:00Z',
  List<Map<String, dynamic>>? sellingOptions,
}) => {
  'id': id,
  'name': name,
  'barcode': barcode,
  'category': category,
  'cost_price_paise': costPricePaise,
  'cost_basis_base_quantity': costBasisBaseQuantity,
  'default_selling_price_paise': defaultSellingPricePaise,
  'base_unit': baseUnit,
  'low_stock_threshold': lowStockThreshold,
  'version': version,
  'is_active': isActive,
  'deactivated_at': deactivatedAt,
  'primary_image_id': primaryImageId,
  'image_count': imageCount,
  'created_at': createdAt,
  'updated_at': updatedAt,
  'selling_options': sellingOptions ?? [catalogOptionJson()],
};

void main() {
  group('SyncManifest', () {
    test('maps every backend field and normalises timestamps to UTC', () {
      final manifest = SyncManifest.fromJson(
        manifestJson(generatedAt: '2026-10-17T15:30:00+05:30'),
        expectedStoreId: 'store-1',
      );

      expect(manifest.storeId, 'store-1');
      expect(manifest.catalogRevision, 42);
      expect(manifest.stockRevision, 193);
      expect(manifest.embeddingRevision, 7);
      expect(manifest.embeddingModel.id, 'dinov2-small-onnx-v1');
      expect(manifest.embeddingModel.dimension, 384);
      expect(
        manifest.embeddingModel.encoding,
        EmbeddingEncoding.float32LeBase64,
      );
      expect(manifest.generatedAt, DateTime.utc(2026, 10, 17, 10));
      expect(manifest.generatedAt.isUtc, isTrue);
    });

    test('rejects a manifest for a different store', () {
      expect(
        () => SyncManifest.fromJson(
          manifestJson(storeId: 'store-2'),
          expectedStoreId: 'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );
    });

    test('rejects an empty store id', () {
      expect(
        () => SyncManifest.fromJson(
          manifestJson(storeId: ''),
          expectedStoreId: 'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => SyncManifest.fromJson(manifestJson(), expectedStoreId: '  '),
        throwsA(isA<SyncPayloadException>()),
      );
    });

    test('rejects non-positive revisions', () {
      for (final json in [
        manifestJson(catalogRevision: 0),
        manifestJson(stockRevision: -1),
        manifestJson(embeddingRevision: 0),
      ]) {
        expect(
          () => SyncManifest.fromJson(json, expectedStoreId: 'store-1'),
          throwsA(isA<SyncPayloadException>()),
        );
      }
    });

    test('rejects an unknown embedding encoding', () {
      expect(
        () => SyncManifest.fromJson(
          manifestJson(encoding: 'float64_be_base64'),
          expectedStoreId: 'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );
    });

    test('rejects a missing embedding model id', () {
      expect(
        () => SyncManifest.fromJson(
          manifestJson(modelId: ''),
          expectedStoreId: 'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );
    });
  });

  group('CatalogSnapshot', () {
    test('maps products including inactive ones and preserves versions', () {
      final snapshot = CatalogSnapshot.fromJson({
        'store_id': 'store-1',
        'revision': 43,
        'products': [
          catalogProductJson(
            sellingOptions: [
              catalogOptionJson(id: 'opt-active', sortOrder: 1, version: 4),
              catalogOptionJson(
                id: 'opt-inactive',
                sortOrder: 0,
                version: 9,
                isActive: false,
                barcode: '8900000000002',
              ),
            ],
          ),
          catalogProductJson(
            id: 'prod-2',
            name: 'Retired rice',
            version: 11,
            isActive: false,
            deactivatedAt: '2026-10-13T08:00:00Z',
            barcode: null,
            sellingOptions: const [],
          ),
        ],
      }, expectedStoreId: 'store-1');

      expect(snapshot.storeId, 'store-1');
      expect(snapshot.revision, 43);
      expect(snapshot.products, hasLength(2));

      final rice = snapshot.products.first;
      expect(rice.id, 'prod-1');
      expect(rice.name, 'Rice');
      expect(rice.barcode, '8901234567890');
      expect(rice.category, 'Staples');
      expect(rice.costPricePaise, 120000);
      expect(rice.costBasisBaseQuantity, 25000);
      expect(rice.defaultSellingPricePaise, 140000);
      expect(rice.baseUnit, BaseUnit.gram);
      expect(rice.lowStockThresholdBaseQuantity, 5000);
      expect(rice.version, 8);
      expect(rice.isActive, isTrue);
      expect(rice.primaryImageId, isNull);
      expect(rice.imageCount, 2);
      expect(rice.createdAt, DateTime.utc(2026, 10, 1, 9));
      expect(rice.updatedAt, DateTime.utc(2026, 10, 12, 12));
      expect(rice.sellingOptions, hasLength(2));

      final active = rice.activeSellingOptions.single;
      expect(active.id, 'opt-active');
      expect(active.productId, 'prod-1');
      expect(active.label, 'Loose per kg');
      expect(active.kind, SellingOptionKind.measured);
      expect(active.baseUnitsPerInputUnit, 1000);
      expect(active.pricePaise, 6000);
      expect(active.pricedBaseQuantity, 1000);
      expect(active.sortOrder, 1);
      expect(active.version, 4);
      expect(active.isActive, isTrue);
      expect(active.barcode, isNull);

      final inactive = rice.inactiveSellingOptions.single;
      expect(inactive.id, 'opt-inactive');
      expect(inactive.version, 9);
      expect(inactive.isActive, isFalse);
      expect(inactive.barcode, '8900000000002');

      final retired = snapshot.products[1];
      expect(retired.id, 'prod-2');
      expect(retired.isActive, isFalse);
      expect(retired.barcode, isNull);
      expect(retired.version, 11);
      expect(retired.deactivatedAt, DateTime.utc(2026, 10, 13, 8));
      expect(retired.sellingOptions, isEmpty);
    });

    test('accepts an empty product list', () {
      final snapshot = CatalogSnapshot.fromJson({
        'store_id': 'store-1',
        'revision': 1,
        'products': const [],
      }, expectedStoreId: 'store-1');

      expect(snapshot.products, isEmpty);
      expect(snapshot.revision, 1);
    });

    test('rejects a wrong store id and non-positive revision', () {
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-2',
          'revision': 1,
          'products': const [],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 0,
          'products': const [],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
    });

    test('rejects missing product and option ids', () {
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 1,
          'products': [catalogProductJson(id: '')],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 1,
          'products': [
            catalogProductJson(sellingOptions: [catalogOptionJson(id: '')]),
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
    });

    test('rejects unknown base units, kinds, and non-positive versions', () {
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 1,
          'products': [catalogProductJson(baseUnit: 'litre')],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 1,
          'products': [
            catalogProductJson(
              sellingOptions: [catalogOptionJson(kind: 'weird')],
            ),
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 1,
          'products': [catalogProductJson(version: 0)],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 1,
          'products': [
            catalogProductJson(sellingOptions: [catalogOptionJson(version: 0)]),
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
    });
  });

  group('StockSnapshot', () {
    test('parses committed_base_quantity and defaults it to 0 when absent', () {
      final snapshot = StockSnapshot.fromJson({
        'store_id': 'store-1',
        'revision': 1,
        'items': [
          {
            'product_id': 'prod-1',
            'stock_base_quantity': 1000,
            'committed_base_quantity': 800,
            'product_version': 1,
            'updated_at': '2026-10-17T10:00:00Z',
          },
          {
            'product_id': 'prod-2',
            'stock_base_quantity': 5,
            'product_version': 1,
            'updated_at': '2026-10-17T10:00:00Z',
          },
        ],
      }, expectedStoreId: 'store-1');

      expect(snapshot.items.first.committedBaseQuantity, 800);
      expect(snapshot.items[1].committedBaseQuantity, 0);
    });

    test('maps product ids, quantities and product versions', () {
      final snapshot = StockSnapshot.fromJson({
        'store_id': 'store-1',
        'revision': 194,
        'items': [
          {
            'product_id': 'prod-1',
            'stock_base_quantity': 17500,
            'product_version': 9,
            'updated_at': '2026-10-17T10:00:00Z',
          },
          {
            'product_id': 'prod-2',
            'stock_base_quantity': 0,
            'product_version': 3,
            'updated_at': '2026-10-16T18:30:00+05:30',
          },
        ],
      }, expectedStoreId: 'store-1');

      expect(snapshot.revision, 194);
      expect(snapshot.items, hasLength(2));
      expect(snapshot.items.first.productId, 'prod-1');
      expect(snapshot.items.first.stockBaseQuantity, 17500);
      expect(snapshot.items.first.productVersion, 9);
      expect(snapshot.items.first.updatedAt, DateTime.utc(2026, 10, 17, 10));
      expect(snapshot.items[1].updatedAt, DateTime.utc(2026, 10, 16, 13));
    });

    test('accepts empty item lists', () {
      final snapshot = StockSnapshot.fromJson({
        'store_id': 'store-1',
        'revision': 5,
        'items': const [],
      }, expectedStoreId: 'store-1');
      expect(snapshot.items, isEmpty);
    });

    test('rejects missing ids, non-positive versions, and wrong store', () {
      expect(
        () => StockSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 5,
          'items': [
            {
              'product_id': '',
              'stock_base_quantity': 1,
              'product_version': 1,
              'updated_at': '2026-10-17T10:00:00Z',
            },
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => StockSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 5,
          'items': [
            {
              'product_id': 'p',
              'stock_base_quantity': 1,
              'product_version': 0,
              'updated_at': '2026-10-17T10:00:00Z',
            },
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => StockSnapshot.fromJson({
          'store_id': 'store-9',
          'revision': 5,
          'items': const [],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
    });
  });

  group('EmbeddingSnapshot', () {
    test('decodes Base64 vectors to the expected Float32 bytes', () {
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
      final snapshot = EmbeddingSnapshot.fromJson({
        'store_id': 'store-1',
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
      }, expectedStoreId: 'store-1');

      expect(snapshot.modelId, 'dinov2-small-onnx-v1');
      expect(snapshot.dimension, 2);
      expect(snapshot.encoding, EmbeddingEncoding.float32LeBase64);
      expect(snapshot.items.single.imageId, 'img-1');
      expect(snapshot.items.single.productId, 'prod-1');
      expect(snapshot.items.single.vectorBytes, isA<Uint8List>());
      expect(snapshot.items.single.vectorBytes, bytes);
    });

    test('accepts an empty item list', () {
      final snapshot = EmbeddingSnapshot.fromJson({
        'store_id': 'store-1',
        'revision': 8,
        'model_id': 'model',
        'dimension': 384,
        'encoding': 'float32_le_base64',
        'items': const [],
      }, expectedStoreId: 'store-1');
      expect(snapshot.items, isEmpty);
    });

    test('rejects a vector whose byte length is not dimension * 4', () {
      expect(
        () => EmbeddingSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 8,
          'model_id': 'model',
          'dimension': 2,
          'encoding': 'float32_le_base64',
          'items': [
            {
              'image_id': 'img-1',
              'product_id': 'prod-1',
              'vector': base64Encode(Uint8List.fromList([1, 2, 3])),
            },
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
    });

    test('rejects a dimension other than the advertised one', () {
      expect(
        () => EmbeddingSnapshot.fromJson(
          {
            'store_id': 'store-1',
            'revision': 8,
            'model_id': 'model',
            'dimension': 2,
            'encoding': 'float32_le_base64',
            'items': const [],
          },
          expectedStoreId: 'store-1',
          expectedDimension: 384,
        ),
        throwsA(isA<SyncPayloadException>()),
      );
    });

    test('rejects unknown encoding, invalid Base64, and missing ids', () {
      final base = {
        'store_id': 'store-1',
        'revision': 8,
        'model_id': 'model',
        'dimension': 2,
        'encoding': 'float32_le_base64',
        'items': const [],
      };
      expect(
        () => EmbeddingSnapshot.fromJson({
          ...base,
          'encoding': 'int8',
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => EmbeddingSnapshot.fromJson({
          ...base,
          'items': [
            {
              'image_id': 'img-1',
              'product_id': 'prod-1',
              'vector': 'not-base64!!',
            },
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => EmbeddingSnapshot.fromJson({
          ...base,
          'items': [
            {
              'image_id': '',
              'product_id': 'prod-1',
              'vector': base64Encode(
                Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
              ),
            },
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => EmbeddingSnapshot.fromJson({
          ...base,
          'revision': 0,
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(
        () => EmbeddingSnapshot.fromJson({
          ...base,
          'store_id': 'other',
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );
    });
  });
}
