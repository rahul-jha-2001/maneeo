import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/inventory/data/remote_product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

class _FakeApiClient extends Fake implements ApiClient {
  _FakeApiClient({this.getHandler, this.postHandler, this.patchHandler});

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

  @override
  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParams,
    Map<String, String>? headers,
    bool includeStoreContext = true,
  }) async {
    if (getHandler != null) return getHandler!(path, queryParams);
    throw UnimplementedError('GET $path');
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
}

void main() {
  group('RemoteProductRepository - JSON mapping', () {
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
          ],
          'retired_selling_options': [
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
      'throws FormatException on unexpected lifecycle in selling_options',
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
                'is_active': false,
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
      'update sends cost basis, active options only, and never retired options',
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
              ],
              'retired_selling_options': [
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
        expect(sentOptions, hasLength(1));
        final sentOptionIds = sentOptions
            .map((o) => (o as Map<String, dynamic>)['id'])
            .toList();
        expect(sentOptionIds, contains('22222222-2222-4222-8222-222222222222'));
        expect(
          sentOptionIds,
          isNot(contains('33333333-3333-4333-8333-333333333333')),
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
}
