import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/features/inventory/data/remote_product_repository.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

class _FakeApiClient extends Fake implements ApiClient {
  _FakeApiClient({
    this.getHandler,
    this.postHandler,
    this.patchHandler,
    this.putHandler,
    this.deleteHandler,
  });

  final Future<dynamic> Function(String path, Map<String, String>? queryParams)?
  getHandler;
  final Future<dynamic> Function(
    String path,
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
  )?
  postHandler;
  final Future<dynamic> Function(
    String path,
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
  )?
  patchHandler;
  final Future<dynamic> Function(
    String path,
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
  )?
  putHandler;
  final Future<dynamic> Function(
    String path,
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
  )?
  deleteHandler;

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (getHandler != null) {
      return getHandler!(path, queryParams?.cast<String, String>());
    }
    throw UnimplementedError('GET $path');
  }

  @override
  Future<dynamic> delete(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (deleteHandler != null) {
      return deleteHandler!(path, body, idempotencyKey, ifMatch);
    }
    throw UnimplementedError('DELETE $path');
  }

  @override
  Future<dynamic> post(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (postHandler != null) {
      return postHandler!(path, body, idempotencyKey, ifMatch);
    }
    throw UnimplementedError('POST $path');
  }

  @override
  Future<dynamic> patch(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (patchHandler != null) {
      return patchHandler!(path, body, idempotencyKey, ifMatch);
    }
    throw UnimplementedError('PATCH $path');
  }

  @override
  Future<dynamic> put(
    String path, {
    dynamic body,
    String? idempotencyKey,
    int? ifMatch,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (putHandler != null) {
      return putHandler!(path, body, idempotencyKey, ifMatch);
    }
    throw UnimplementedError('PUT $path');
  }
}

Future<Product> _productFrom(Map<String, dynamic> json) async {
  // Goes through the repository mapping so tests start from a real Product.
  final repo = RemoteProductRepository(
    apiClient: _FakeApiClient(getHandler: (path, _) async => json),
  );
  return (await repo.getById('p-1'))!;
}

void main() {
  Map<String, dynamic> productJson({
    bool isActive = true,
    String? deactivatedAt,
    int version = 2,
    List<Map<String, dynamic>>? options,
  }) => {
    'id': 'p-1',
    'name': 'Choco Pie',
    'barcode': '890900000001',
    'cost_price_paise': 1000,
    'default_selling_price_paise': 1500,
    'base_unit': 'piece',
    'stock_base_quantity': 120,
    'version': version,
    'is_active': isActive,
    'deactivated_at': deactivatedAt,
    'selling_options':
        options ??
        [
          {
            'id': '00000000-0000-4000-8000-000000000001',
            'label': 'Single pie',
            'base_units_per_input_unit': 1,
            'price_paise': 1500,
            'priced_base_quantity': 1,
            'sort_order': 0,
            'kind': 'fixed',
            'is_active': true,
            'version': 1,
          },
          {
            'id': '00000000-0000-4000-8000-000000000002',
            'label': 'Box of 12',
            'base_units_per_input_unit': 12,
            'price_paise': 16000,
            'priced_base_quantity': 12,
            'sort_order': 1,
            'kind': 'fixed',
            'is_active': false,
            'barcode': '890900000002',
            'version': 3,
          },
        ],
    'created_at': '2026-10-12T10:00:00.000Z',
    'updated_at': '2026-10-12T12:00:00.000Z',
  };

  group('RemoteProductRepository - changeBarcode', () {
    test('puts the new code with version and key, product level', () async {
      String? seenPath;
      dynamic seenBody;
      int? seenIfMatch;
      String? seenKey;
      final repo = RemoteProductRepository(
        apiClient: _FakeApiClient(
          getHandler: (path, _) async => productJson(),
          putHandler: (path, body, key, ifMatch) async {
            seenPath = path;
            seenBody = body;
            seenIfMatch = ifMatch;
            seenKey = key;
            return productJson(version: 3)..['barcode'] = '890900009999';
          },
        ),
      );
      final product = await _productFrom(productJson());

      final updated = await repo.changeBarcode(
        product,
        code: '890900009999',
        idempotencyKey: 'key-9',
      );

      expect(seenPath, '/api/v1/products/p-1/barcode');
      expect(seenBody, {'code': '890900009999'});
      expect(seenIfMatch, 2);
      expect(seenKey, 'key-9');
      expect(updated.barcode, '890900009999');
      expect(updated.version, 3);
    });

    test('names the pack and can clear the code', () async {
      dynamic seenBody;
      final repo = RemoteProductRepository(
        apiClient: _FakeApiClient(
          getHandler: (path, _) async => productJson(),
          putHandler: (path, body, key, ifMatch) async {
            seenBody = body;
            return productJson(version: 3);
          },
        ),
      );
      final product = await _productFrom(productJson());

      await repo.changeBarcode(
        product,
        sellingOptionId: '00000000-0000-4000-8000-000000000001',
        code: null,
        idempotencyKey: 'key-10',
      );

      expect(seenBody, {
        'code': null,
        'selling_option_id': '00000000-0000-4000-8000-000000000001',
      });
    });
  });

  group('RemoteProductRepository - product and option lifecycle', () {
    test(
      'splits the single options list by is_active and maps lifecycle',
      () async {
        final client = _FakeApiClient(
          getHandler: (path, _) async => productJson(
            isActive: false,
            deactivatedAt: '2026-10-13T08:00:00.000Z',
          ),
        );

        final product = await RemoteProductRepository(apiClient: client)
            .getById('p-1');

        expect(product!.isActive, isFalse);
        expect(product.deactivatedAt, DateTime.utc(2026, 10, 13, 8));
        expect(product.sellingOptions.map((o) => o.id), [
          '00000000-0000-4000-8000-000000000001',
        ]);
        expect(product.retiredSellingOptions.map((o) => o.id), [
          '00000000-0000-4000-8000-000000000002',
        ]);
        expect(product.retiredSellingOptions.single.isActive, isFalse);
        expect(product.retiredSellingOptions.single.barcode, '890900000002');
      },
    );

    test('a product without lifecycle fields is active', () async {
      final json = productJson()
        ..remove('is_active')
        ..remove('deactivated_at');
      final client = _FakeApiClient(getHandler: (path, _) async => json);

      final product = await RemoteProductRepository(apiClient: client)
          .getById('p-1');

      expect(product!.isActive, isTrue);
    });

    test(
      'listProducts asks for inactive, negative, or all only when requested',
      () async {
        final queries = <Map<String, String>?>[];
        final client = _FakeApiClient(
          getHandler: (path, params) async {
            queries.add(params);
            return {'items': <dynamic>[]};
          },
        );
        final repo = RemoteProductRepository(apiClient: client);

        await repo.listProducts();
        await repo.listProducts(status: ProductListStatus.inactive);
        await repo.listProducts(status: ProductListStatus.negative);
        await repo.listProducts(status: ProductListStatus.all);

        expect(queries[0]!.containsKey('status'), isFalse);
        expect(queries[1]!['status'], 'inactive');
        expect(queries[2]!['status'], 'negative');
        expect(queries[3]!['status'], 'all');
      },
    );

    test(
      'deactivateProduct posts with version and key and maps the result',
      () async {
        String? seenPath;
        int? seenIfMatch;
        String? seenKey;
        final client = _FakeApiClient(
          postHandler: (path, body, key, ifMatch) async {
            seenPath = path;
            seenIfMatch = ifMatch;
            seenKey = key;
            return productJson(
              isActive: false,
              deactivatedAt: '2026-10-13T08:00:00.000Z',
              version: 3,
            );
          },
        );
        final repo = RemoteProductRepository(apiClient: client);
        final current = await _productFrom(productJson());

        final result = await repo.deactivateProduct(
          current,
          idempotencyKey: 'key-1',
        );

        expect(seenPath, '/api/v1/products/p-1/deactivate');
        expect(seenIfMatch, 2);
        expect(seenKey, 'key-1');
        expect(result.isActive, isFalse);
        expect(result.version, 3);
      },
    );

    test('restoreProduct posts to the restore route', () async {
      String? seenPath;
      final client = _FakeApiClient(
        postHandler: (path, body, key, ifMatch) async {
          seenPath = path;
          return productJson(version: 4);
        },
      );
      final repo = RemoteProductRepository(apiClient: client);

      final result = await repo.restoreProduct(
        await _productFrom(productJson(isActive: false, version: 3)),
        idempotencyKey: 'key-2',
      );

      expect(seenPath, '/api/v1/products/p-1/restore');
      expect(result.isActive, isTrue);
    });

    test(
      'updateProduct sends every option with an explicit is_active',
      () async {
        Map<String, dynamic>? sent;
        final client = _FakeApiClient(
          patchHandler: (path, body, key, ifMatch) async {
            sent = body as Map<String, dynamic>;
            return productJson(version: 3);
          },
        );
        final repo = RemoteProductRepository(apiClient: client);

        await repo.updateProduct(await _productFrom(productJson()));

        final options = (sent!['selling_options'] as List).cast<Map>();
        expect(options, hasLength(2));
        final byLabel = {for (final o in options) o['label']: o};
        expect(byLabel['Single pie']!['is_active'], true);
        expect(byLabel['Box of 12']!['is_active'], false);
        expect(byLabel['Box of 12']!['barcode'], '890900000002');
      },
    );

    test(
      'inactive_product and inactive_option resolutions are typed',
      () async {
        final responses = <Map<String, dynamic>>[
          {
            'resolution': 'inactive_product',
            'product': productJson(isActive: false),
          },
          {
            'resolution': 'inactive_option',
            'product': productJson(),
            'selling_option_id': '00000000-0000-4000-8000-000000000002',
          },
        ];
        final client = _FakeApiClient(
          getHandler: (path, params) async => responses.removeAt(0),
        );
        final repo = RemoteProductRepository(apiClient: client);

        final first = await repo.resolveBarcode('890900000001');
        final second = await repo.resolveBarcode('890900000002');

        expect(first, isA<InactiveProductResolution>());
        expect((first as InactiveProductResolution).product.isActive, isFalse);
        expect(second, isA<InactiveOptionResolution>());
        expect(
          (second as InactiveOptionResolution).sellingOptionId,
          '00000000-0000-4000-8000-000000000002',
        );
        expect(second.product.id, 'p-1');
      },
    );
  });

  group('RemoteProductRepository - JSON mapping', () {
    test(
      'maps primary image id and image count, defaulting when absent',
      () async {
        final withImages = await _productFrom(
          productJson()
            ..['primary_image_id'] = 'img-1'
            ..['image_count'] = 2,
        );
        expect(withImages.primaryImageId, 'img-1');
        expect(withImages.imageCount, 2);

        final without = await _productFrom(productJson());
        expect(without.primaryImageId, isNull);
        expect(without.imageCount, 0);
      },
    );

    test('parses cost basis, option barcodes, active/retired options, and UTC timestamps', () async {
      final client = _FakeApiClient(
        getHandler: (path, _) async => {
          'id': 'p-1',
          'name': 'Rice',
          'barcode': '123456',
          'category': 'Grains',
          'cost_price_paise': 4000,
          'cost_basis_base_quantity': 1000,
          'default_selling_price_paise': 6000,
          'base_unit': 'gram',
          'stock_base_quantity': 10000,
          'low_stock_threshold': 2000,
          'version': 3,
          'selling_options': [
            {
              'id': 'opt-1',
              'label': '1 kg',
              'base_units_per_input_unit': 1000,
              'price_paise': 6000,
              'priced_base_quantity': 1000,
              'sort_order': 0,
              'kind': 'measured',
              'is_active': true,
              'barcode': null,
              'version': 1,
            },
            {
              'id': 'opt-retired',
              'label': 'Old 5 kg',
              'base_units_per_input_unit': 5000,
              'price_paise': 28000,
              'priced_base_quantity': 5000,
              'sort_order': 1,
              'kind': 'fixed',
              'is_active': false,
              'barcode': '555000',
              'version': 2,
            },
          ],
          'created_at': '2026-10-12T10:00:00.000Z',
          'updated_at': '2026-10-12T12:00:00.000Z',
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      final product = await repo.getById('p-1');

      expect(product, isNotNull);
      expect(product!.costBasisBaseQuantity, 1000);
      expect(product.createdAt.isUtc, isTrue);
      expect(product.updatedAt.isUtc, isTrue);

      // Active options
      expect(product.sellingOptions, hasLength(1));
      expect(product.sellingOptions.single.id, 'opt-1');
      expect(product.sellingOptions.single.kind, SellingOptionKind.measured);
      expect(product.sellingOptions.single.isActive, isTrue);
      expect(product.sellingOptions.single.barcode, isNull);

      // Retired options
      expect(product.retiredSellingOptions, hasLength(1));
      expect(product.retiredSellingOptions.single.id, 'opt-retired');
      expect(
        product.retiredSellingOptions.single.kind,
        SellingOptionKind.fixed,
      );
      expect(product.retiredSellingOptions.single.isActive, isFalse);
      expect(product.retiredSellingOptions.single.barcode, '555000');
    });

    test('parses explicit null cost_basis_base_quantity', () async {
      final client = _FakeApiClient(
        getHandler: (path, _) async => {
          'id': 'p-2',
          'name': 'Soap',
          'cost_price_paise': 100,
          'cost_basis_base_quantity': null,
          'default_selling_price_paise': 150,
          'base_unit': 'piece',
          'stock_base_quantity': 10,
          'selling_options': [
            {
              'id': 'opt-2',
              'label': 'piece',
              'base_units_per_input_unit': 1,
              'price_paise': 150,
              'priced_base_quantity': 1,
              'sort_order': 0,
              'kind': 'fixed',
              'is_active': true,
            },
          ],
          'created_at': '2026-10-12T10:00:00.000Z',
          'updated_at': '2026-10-12T10:00:00.000Z',
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      final product = await repo.getById('p-2');
      expect(product!.costBasisBaseQuantity, isNull);
    });

    test('throws FormatException on unknown base_unit', () async {
      final client = _FakeApiClient(
        getHandler: (path, _) async => {
          'id': 'p-3',
          'name': 'Unknown Unit Product',
          'cost_price_paise': 100,
          'default_selling_price_paise': 150,
          'base_unit': 'stone',
          'stock_base_quantity': 10,
          'selling_options': [],
          'created_at': '2026-10-12T10:00:00.000Z',
          'updated_at': '2026-10-12T10:00:00.000Z',
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      expect(() => repo.getById('p-3'), throwsA(isA<FormatException>()));
    });

    test(
      'throws FormatException on missing or unknown selling option kind',
      () async {
        final client = _FakeApiClient(
          getHandler: (path, _) async => {
            'id': 'p-4',
            'name': 'Invalid Option Kind',
            'cost_price_paise': 100,
            'default_selling_price_paise': 150,
            'base_unit': 'piece',
            'stock_base_quantity': 10,
            'selling_options': [
              {
                'id': 'opt-bad',
                'label': 'piece',
                'base_units_per_input_unit': 1,
                'price_paise': 150,
                'priced_base_quantity': 1,
                'sort_order': 0,
                'kind': 'custom_bundle',
                'is_active': true,
              },
            ],
            'created_at': '2026-10-12T10:00:00.000Z',
            'updated_at': '2026-10-12T10:00:00.000Z',
          },
        );

        final repo = RemoteProductRepository(apiClient: client);
        expect(() => repo.getById('p-4'), throwsA(isA<FormatException>()));
      },
    );

    test(
      'throws FormatException when a selling option has no boolean is_active',
      () async {
        final client = _FakeApiClient(
          getHandler: (path, _) async => {
            'id': 'p-5',
            'name': 'Inactive in active collection',
            'cost_price_paise': 100,
            'default_selling_price_paise': 150,
            'base_unit': 'piece',
            'stock_base_quantity': 10,
            'selling_options': [
              {
                'id': 'opt-bad-active',
                'label': 'piece',
                'base_units_per_input_unit': 1,
                'price_paise': 150,
                'priced_base_quantity': 1,
                'sort_order': 0,
                'kind': 'fixed',
                'is_active': 'no',
              },
            ],
            'created_at': '2026-10-12T10:00:00.000Z',
            'updated_at': '2026-10-12T10:00:00.000Z',
          },
        );

        final repo = RemoteProductRepository(apiClient: client);
        expect(() => repo.getById('p-5'), throwsA(isA<FormatException>()));
      },
    );
  });

  group('RemoteProductRepository - request construction', () {
    test(
      'create sends catalogue provenance, cost basis, kind and barcode',
      () async {
        Map<String, dynamic>? recordedBody;
        final client = _FakeApiClient(
          postHandler: (path, body, key, ifMatch) async {
            recordedBody = body as Map<String, dynamic>;
            return {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Created Rice',
              'cost_price_paise': 4000,
              'cost_basis_base_quantity': 1000,
              'default_selling_price_paise': 5000,
              'base_unit': 'gram',
              'stock_base_quantity': 0,
              'selling_options': [
                {
                  'id': '22222222-2222-4222-8222-222222222222',
                  'label': '1 kg',
                  'base_units_per_input_unit': 1000,
                  'price_paise': 5000,
                  'priced_base_quantity': 1000,
                  'sort_order': 0,
                  'kind': 'measured',
                  'is_active': true,
                  'barcode': '1234567890',
                },
              ],
              'created_at': '2026-10-12T10:00:00.000Z',
              'updated_at': '2026-10-12T10:00:00.000Z',
            };
          },
        );

        final repo = RemoteProductRepository(apiClient: client);
        await repo.createProduct(
          ProductDraft(
            catalogEntryId: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
            name: 'Created Rice',
            costPricePaise: 4000,
            costBasisBaseQuantity: 1000,
            defaultSellingPricePaise: 5000,
            baseUnit: BaseUnit.gram,
            sellingOptions: const [
              SellingOptionDraft(
                label: '1 kg',
                baseUnitsPerInputUnit: 1000,
                pricePaise: 5000,
                pricedBaseQuantity: 1000,
                kind: SellingOptionKind.measured,
                barcode: '1234567890',
              ),
            ],
          ),
        );

        expect(recordedBody, isNotNull);
        expect(
          recordedBody!['catalog_entry_id'],
          'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
        );
        expect(recordedBody!['cost_basis_base_quantity'], 1000);
        final sentOptions = recordedBody!['selling_options'] as List<dynamic>;
        expect(sentOptions, hasLength(1));
        final sentOpt = sentOptions.first as Map<String, dynamic>;
        expect(sentOpt['kind'], 'measured');
        expect(sentOpt['barcode'], '1234567890');
      },
    );

    test(
      'update sends cost basis and every option, inactive ones explicitly off',
      () async {
        Map<String, dynamic>? recordedBody;
        final client = _FakeApiClient(
          patchHandler: (path, body, key, ifMatch) async {
            recordedBody = body as Map<String, dynamic>;
            return {
              'id': '11111111-1111-4111-8111-111111111111',
              'name': 'Updated Rice',
              'cost_price_paise': 4000,
              'cost_basis_base_quantity': 1000,
              'default_selling_price_paise': 5000,
              'base_unit': 'gram',
              'stock_base_quantity': 0,
              'selling_options': [
                {
                  'id': '22222222-2222-4222-8222-222222222222',
                  'label': '1 kg',
                  'base_units_per_input_unit': 1000,
                  'price_paise': 5000,
                  'priced_base_quantity': 1000,
                  'sort_order': 0,
                  'kind': 'measured',
                  'is_active': true,
                },
                {
                  'id': '33333333-3333-4333-8333-333333333333',
                  'label': 'Old Sack',
                  'base_units_per_input_unit': 25000,
                  'price_paise': 100000,
                  'priced_base_quantity': 25000,
                  'sort_order': 1,
                  'kind': 'fixed',
                  'is_active': false,
                },
              ],
              'created_at': '2026-10-12T10:00:00.000Z',
              'updated_at': '2026-10-12T10:00:00.000Z',
            };
          },
        );

        final repo = RemoteProductRepository(apiClient: client);
        final activeOption = SellingOption(
          id: '22222222-2222-4222-8222-222222222222',
          productId: '11111111-1111-4111-8111-111111111111',
          label: '1 kg',
          baseUnitsPerInputUnit: 1000,
          pricePaise: 5000,
          pricedBaseQuantity: 1000,
          sortOrder: 0,
          kind: SellingOptionKind.measured,
          isActive: true,
        );
        final retiredOption = SellingOption(
          id: '33333333-3333-4333-8333-333333333333',
          productId: '11111111-1111-4111-8111-111111111111',
          label: 'Old Sack',
          baseUnitsPerInputUnit: 25000,
          pricePaise: 100000,
          pricedBaseQuantity: 25000,
          sortOrder: 1,
          kind: SellingOptionKind.fixed,
          isActive: false,
        );

        final product = Product(
          id: '11111111-1111-4111-8111-111111111111',
          name: 'Rice',
          costPricePaise: 4000,
          costBasisBaseQuantity: 1000,
          defaultSellingPricePaise: 5000,
          baseUnit: BaseUnit.gram,
          stockBaseQuantity: 100,
          sellingOptions: [activeOption],
          retiredSellingOptions: [retiredOption],
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        );

        await repo.updateProduct(product);

        expect(recordedBody, isNotNull);
        expect(recordedBody!['cost_basis_base_quantity'], 1000);
        final sentOptions = recordedBody!['selling_options'] as List<dynamic>;
        expect(sentOptions, hasLength(2));
        final byId = {
          for (final o in sentOptions.cast<Map<String, dynamic>>()) o['id']: o,
        };
        expect(
          byId['22222222-2222-4222-8222-222222222222']!['is_active'],
          isTrue,
        );
        expect(
          byId['33333333-3333-4333-8333-333333333333']!['is_active'],
          isFalse,
        );
      },
    );

    test('new draft option IDs in update remain null', () async {
      Map<String, dynamic>? recordedBody;
      final client = _FakeApiClient(
        patchHandler: (path, body, key, ifMatch) async {
          recordedBody = body as Map<String, dynamic>;
          return {
            'id': '11111111-1111-4111-8111-111111111111',
            'name': 'Rice',
            'cost_price_paise': 4000,
            'default_selling_price_paise': 5000,
            'base_unit': 'gram',
            'stock_base_quantity': 0,
            'selling_options': [
              {
                'id': '22222222-2222-4222-8222-222222222222',
                'label': 'New Option',
                'base_units_per_input_unit': 1000,
                'price_paise': 5000,
                'priced_base_quantity': 1000,
                'sort_order': 0,
                'kind': 'fixed',
                'is_active': true,
              },
            ],
            'created_at': '2026-10-12T10:00:00.000Z',
            'updated_at': '2026-10-12T10:00:00.000Z',
          };
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      final newDraftOption = SellingOption(
        id: 'temporary-client-id',
        productId: '11111111-1111-4111-8111-111111111111',
        label: 'New Option',
        baseUnitsPerInputUnit: 1000,
        pricePaise: 5000,
        pricedBaseQuantity: 1000,
        sortOrder: 0,
        kind: SellingOptionKind.fixed,
        isActive: true,
      );

      final product = Product(
        id: '11111111-1111-4111-8111-111111111111',
        name: 'Rice',
        costPricePaise: 4000,
        defaultSellingPricePaise: 5000,
        baseUnit: BaseUnit.gram,
        stockBaseQuantity: 0,
        sellingOptions: [newDraftOption],
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      await repo.updateProduct(product);

      final sentOptions = recordedBody!['selling_options'] as List<dynamic>;
      expect(sentOptions.single['id'], isNull);
    });
  });

  group('RemoteProductRepository - resolveBarcode', () {
    test('blank or whitespace code returns UnknownBarcodeResolution without HTTP request', () async {
      var httpCalled = false;
      final client = _FakeApiClient(
        getHandler: (path, _) async {
          httpCalled = true;
          return {};
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      final res1 = await repo.resolveBarcode('');
      final res2 = await repo.resolveBarcode('   ');

      expect(res1, isA<UnknownBarcodeResolution>());
      expect(res2, isA<UnknownBarcodeResolution>());
      expect(httpCalled, isFalse);
    });

    test(
      'maps store_assignment resolution with product and optional option ID',
      () async {
        final client = _FakeApiClient(
          getHandler: (path, params) async {
            expect(path, '/api/v1/barcodes/resolve');
            expect(params?['code'], '890123456');
            return {
              'resolution': 'store_assignment',
              'product': {
                'id': '11111111-1111-4111-8111-111111111111',
                'name': 'Assigned Biscuit',
                'cost_price_paise': 1000,
                'default_selling_price_paise': 2000,
                'base_unit': 'piece',
                'stock_base_quantity': 50,
                'selling_options': [
                  {
                    'id': '22222222-2222-4222-8222-222222222222',
                    'label': 'Pack of 10',
                    'base_units_per_input_unit': 10,
                    'price_paise': 2000,
                    'priced_base_quantity': 10,
                    'sort_order': 0,
                    'kind': 'fixed',
                    'is_active': true,
                    'barcode': '890123456',
                  },
                ],
                'created_at': '2026-10-12T10:00:00.000Z',
                'updated_at': '2026-10-12T10:00:00.000Z',
              },
              'selling_option_id': '22222222-2222-4222-8222-222222222222',
            };
          },
        );

        final repo = RemoteProductRepository(apiClient: client);
        final resolution = await repo.resolveBarcode('890123456');

        expect(resolution, isA<StoreAssignmentResolution>());
        final storeRes = resolution as StoreAssignmentResolution;
        expect(storeRes.product.name, 'Assigned Biscuit');
        expect(
          storeRes.sellingOptionId,
          '22222222-2222-4222-8222-222222222222',
        );
      },
    );

    test('maps catalog_suggestion resolution with complete metadata', () async {
      final client = _FakeApiClient(
        getHandler: (path, params) async {
          return {
            'resolution': 'catalog_suggestion',
            'suggestion': {
              'catalog_entry_id': 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
              'code': '8901030000000',
              'suggested_name': 'Bru Instant Coffee 100g',
              'brand': 'Bru',
              'suggested_category': 'Beverages',
              'net_content_value': 100,
              'net_content_unit': 'gram',
              'source': 'gs1_india',
              'confidence': 'high',
              'last_verified_at': '2026-10-12T08:30:00.000Z',
            },
          };
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      final resolution = await repo.resolveBarcode('8901030000000');

      expect(resolution, isA<CatalogSuggestionResolution>());
      final catRes = resolution as CatalogSuggestionResolution;
      expect(catRes.suggestion.suggestedName, 'Bru Instant Coffee 100g');
      expect(catRes.suggestion.brand, 'Bru');
      expect(catRes.suggestion.suggestedCategory, 'Beverages');
      expect(catRes.suggestion.netContentValue, 100);
      expect(catRes.suggestion.netContentUnit, BaseUnit.gram);
      expect(catRes.suggestion.confidence, CatalogConfidence.high);
      expect(catRes.suggestion.source, 'gs1_india');
      expect(catRes.suggestion.lastVerifiedAt?.isUtc, isTrue);
    });

    test('maps unknown resolution', () async {
      final client = _FakeApiClient(
        getHandler: (path, params) async => {'resolution': 'unknown'},
      );

      final repo = RemoteProductRepository(apiClient: client);
      final resolution = await repo.resolveBarcode('999999999');
      expect(resolution, isA<UnknownBarcodeResolution>());
    });

    test(
      'throws FormatException on unknown resolution discriminator',
      () async {
        final client = _FakeApiClient(
          getHandler: (path, params) async => {'resolution': 'invalid_disc'},
        );

        final repo = RemoteProductRepository(apiClient: client);
        expect(
          () => repo.resolveBarcode('123'),
          throwsA(isA<FormatException>()),
        );
      },
    );
  });

  group('RemoteProductRepository - receiveStock', () {
    test('sends pack receipt payload omitting delta_base_quantity', () async {
      dynamic capturedBody;
      String? capturedKey;

      final client = _FakeApiClient(
        postHandler: (path, body, idempotencyKey, ifMatch) async {
          capturedBody = body;
          capturedKey = idempotencyKey;
          return {'new_stock_base_quantity': 120, 'delta_base_quantity': 20};
        },
        getHandler: (path, params) async {
          return {
            'id': 'prod-123',
            'name': 'Sample Product',
            'cost_price_paise': 100,
            'default_selling_price_paise': 200,
            'base_unit': 'piece',
            'stock_base_quantity': 120,
            'selling_options': [],
            'created_at': '2026-10-12T10:00:00.000Z',
            'updated_at': '2026-10-12T10:00:00.000Z',
          };
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      final updated = await repo.receiveStock(
        productId: 'prod-123',
        receipt: const PackStockReceipt(
          sellingOptionId: '11111111-1111-4111-8111-111111111111',
          packCount: 2,
          totalCostPaise: 210000,
          sellingPricePaise: 230000,
        ),
        idempotencyKey: 'rcpt-key-1',
      );

      expect(updated.stockBaseQuantity, 120);
      expect(capturedKey, 'rcpt-key-1');
      expect(capturedBody, isA<Map<String, dynamic>>());
      final map = capturedBody as Map<String, dynamic>;
      expect(map.containsKey('delta_base_quantity'), isFalse);
      expect(map, {
        'type': 'addition',
        'receipt': {
          'kind': 'pack',
          'selling_option_id': '11111111-1111-4111-8111-111111111111',
          'pack_count': 2,
          'total_cost_paise': 210000,
          'selling_price_paise': 230000,
        },
      });
    });

    test('sends custom receipt payload omitting delta_base_quantity', () async {
      dynamic capturedBody;

      final client = _FakeApiClient(
        postHandler: (path, body, idempotencyKey, ifMatch) async {
          capturedBody = body;
          return {'new_stock_base_quantity': 7500, 'delta_base_quantity': 7500};
        },
        getHandler: (path, params) async {
          return {
            'id': 'prod-custom',
            'name': 'Loose Rice',
            'cost_price_paise': 100,
            'default_selling_price_paise': 200,
            'base_unit': 'gram',
            'stock_base_quantity': 7500,
            'selling_options': [],
            'created_at': '2026-10-12T10:00:00.000Z',
            'updated_at': '2026-10-12T10:00:00.000Z',
          };
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      await repo.receiveStock(
        productId: 'prod-custom',
        receipt: const CustomStockReceipt(
          inputQuantity: '7.5',
          inputUnit: ReceiptInputUnit.kilogram,
          totalCostPaise: 210000,
          sellingPricePaise: 24000,
        ),
        idempotencyKey: 'rcpt-key-2',
      );

      final map = capturedBody as Map<String, dynamic>;
      expect(map.containsKey('delta_base_quantity'), isFalse);
      expect(map, {
        'type': 'addition',
        'receipt': {
          'kind': 'custom',
          'input_quantity': '7.5',
          'input_unit': 'kilogram',
          'total_cost_paise': 210000,
          'selling_price_paise': 24000,
        },
      });
    });
  });

  group('RemoteProductRepository - listStockTransactions ledger snapshots', () {
    test(
      'maps complete ledger snapshots with receipt metadata and UTC timestamps',
      () async {
        final client = _FakeApiClient(
          getHandler: (path, params) async => [
            {
              'id': 'tx-1',
              'product_id': 'p1',
              'delta_base_quantity': 20,
              'type': 'addition',
              'reason': 'Weekly restock',
              'created_at': '2026-10-12T10:00:00.000Z',
              'receipt_kind': 'pack',
              'receipt_selling_option_id': 'opt-1',
              'receipt_input_quantity': '2',
              'receipt_input_unit': 'piece',
              'receipt_unit_label': 'Box of 10',
              'receipt_unit_base_quantity': 10,
              'receipt_total_cost_paise': 5000,
              'receipt_selling_price_paise': 7000,
              'receipt_selling_price_basis_base_quantity': 10,
              'receipt_primary_selling_option_id': 'primary-opt-1',
            },
            {
              'id': 'tx-2',
              'product_id': 'p1',
              'delta_base_quantity': 7500,
              'type': 'addition',
              'reason': null,
              'created_at': '2026-10-12T11:00:00.000Z',
              'receipt_kind': 'custom',
              'receipt_selling_option_id': null,
              'receipt_input_quantity': '7.5',
              'receipt_input_unit': 'kilogram',
              'receipt_unit_label': null,
              'receipt_unit_base_quantity': null,
              'receipt_total_cost_paise': 210000,
            },
          ],
        );

        final repo = RemoteProductRepository(apiClient: client);
        final txs = await repo.listStockTransactions('p1');

        expect(txs.length, 2);

        expect(txs[0].id, 'tx-1');
        expect(txs[0].type, StockTransactionType.addition);
        expect(txs[0].createdAt.isUtc, isTrue);
        expect(txs[0].receiptKind, StockReceiptKind.pack);
        expect(txs[0].receiptSellingOptionId, 'opt-1');
        expect(txs[0].receiptInputQuantity, '2');
        expect(txs[0].receiptInputUnit, ReceiptInputUnit.piece);
        expect(txs[0].receiptUnitLabel, 'Box of 10');
        expect(txs[0].receiptUnitBaseQuantity, 10);
        expect(txs[0].receiptTotalCostPaise, 5000);
        expect(txs[0].receiptSellingPricePaise, 7000);
        expect(txs[0].receiptSellingPriceBasisBaseQuantity, 10);
        expect(txs[0].receiptPrimarySellingOptionId, 'primary-opt-1');

        expect(txs[1].id, 'tx-2');
        expect(txs[1].receiptKind, StockReceiptKind.custom);
        expect(
          txs[1].receiptInputQuantity,
          '7.5',
        ); // preserves exact decimal string!
        expect(txs[1].receiptInputUnit, ReceiptInputUnit.kilogram);
        expect(txs[1].receiptTotalCostPaise, 210000);
        expect(txs[1].receiptSellingPricePaise, isNull);
      },
    );

    test('throws FormatException on unknown transaction type', () async {
      final client = _FakeApiClient(
        getHandler: (path, params) async => [
          {
            'id': 'tx-bad',
            'product_id': 'p1',
            'delta_base_quantity': 10,
            'type': 'unknown_type',
            'created_at': '2026-10-12T10:00:00.000Z',
          },
        ],
      );

      final repo = RemoteProductRepository(apiClient: client);
      expect(
        () => repo.listStockTransactions('p1'),
        throwsA(isA<FormatException>()),
      );
    });

    test('throws FormatException on unknown receipt kind', () async {
      final client = _FakeApiClient(
        getHandler: (path, params) async => [
          {
            'id': 'tx-bad-kind',
            'product_id': 'p1',
            'delta_base_quantity': 10,
            'type': 'addition',
            'receipt_kind': 'weird_kind',
            'created_at': '2026-10-12T10:00:00.000Z',
          },
        ],
      );

      final repo = RemoteProductRepository(apiClient: client);
      expect(
        () => repo.listStockTransactions('p1'),
        throwsA(isA<FormatException>()),
      );
    });

    test('throws FormatException on unknown receipt input unit', () async {
      final client = _FakeApiClient(
        getHandler: (path, params) async => [
          {
            'id': 'tx-bad-unit',
            'product_id': 'p1',
            'delta_base_quantity': 10,
            'type': 'addition',
            'receipt_kind': 'custom',
            'receipt_input_unit': 'gallon',
            'created_at': '2026-10-12T10:00:00.000Z',
          },
        ],
      );

      final repo = RemoteProductRepository(apiClient: client);
      expect(
        () => repo.listStockTransactions('p1'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('RemoteProductRepository - permanentlyDeleteUnusedProduct', () {
    test('sends DELETE with If-Match and Idempotency-Key', () async {
      String? capturedPath;
      String? capturedKey;
      int? capturedIfMatch;

      final client = _FakeApiClient(
        deleteHandler: (path, body, idempotencyKey, ifMatch) async {
          capturedPath = path;
          capturedKey = idempotencyKey;
          capturedIfMatch = ifMatch;
          return null;
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      final product = Product(
        id: 'prod-delete-1',
        name: 'Unused Item',
        costPricePaise: 100,
        defaultSellingPricePaise: 200,
        baseUnit: BaseUnit.piece,
        stockBaseQuantity: 0,
        sellingOptions: const [],
        version: 3,
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );

      await repo.permanentlyDeleteUnusedProduct(
        product,
        idempotencyKey: 'delete-key',
      );

      expect(capturedPath, '/api/v1/products/prod-delete-1');
      expect(capturedIfMatch, 3);
      expect(capturedKey, 'delete-key');
    });

    test('propagates ProductNotDeletableException with reasons', () async {
      final client = _FakeApiClient(
        deleteHandler: (path, body, idempotencyKey, ifMatch) async {
          throw const ProductNotDeletableException('Cannot delete product', [
            'nonzero_stock',
            'ledger_history',
          ]);
        },
      );

      final repo = RemoteProductRepository(apiClient: client);
      final product = Product(
        id: 'prod-delete-2',
        name: 'Used Item',
        costPricePaise: 100,
        defaultSellingPricePaise: 200,
        baseUnit: BaseUnit.piece,
        stockBaseQuantity: 5,
        sellingOptions: const [],
        version: 1,
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );

      expect(
        () => repo.permanentlyDeleteUnusedProduct(
          product,
          idempotencyKey: 'delete-key-2',
        ),
        throwsA(
          isA<ProductNotDeletableException>().having(
            (e) => e.reasons,
            'reasons',
            ['nonzero_stock', 'ledger_history'],
          ),
        ),
      );
    });
  });
}
