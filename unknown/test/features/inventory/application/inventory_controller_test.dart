import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/storage/product_image_store.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';

final class _FakeImageStore extends ProductImageStore {
  @override
  Future<String> persistSelected(String sourcePath) async => sourcePath;
}

final class _CaptureRepository implements ProductRepository {
  Product? lastUpdated;
  String? lastUpdateKey;

  @override
  Future<Product> updateProduct(
    Product product, {
    String? idempotencyKey,
  }) async {
    lastUpdated = product;
    lastUpdateKey = idempotencyKey;
    return product;
  }

  @override
  Future<Product> createProduct(
    ProductDraft draft, {
    String? idempotencyKey,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<Product?> findByBarcode(String barcode) async => null;

  @override
  Future<Product?> getById(String id) async => null;

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
  }) async => [];

  @override
  Future<List<StockTransaction>> listStockTransactions(
    String productId,
  ) async => [];

  @override
  Stream<List<Product>> watchProducts({String query = ''}) =>
      const Stream.empty();

  @override
  Future<BarcodeResolution> resolveBarcode(String code) async =>
      const UnknownBarcodeResolution();

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) => throw UnsupportedError('Not used');

  @override
  Future<void> deleteProduct(
    Product product, {
    required String idempotencyKey,
  }) async {}
}

void main() {
  group('InventoryController option identity', () {
    test('preserving IDs of remaining options when the first additional option is removed', () async {
      final repo = _CaptureRepository();
      var invalidations = 0;
      final controller = InventoryController(
        repository: repo,
        imageStore: _FakeImageStore(),
        invalidateProducts: () => invalidations++,
      );

      final existingProduct = Product(
        id: 'prod-1',
        name: 'Rice',
        costPricePaise: 4000,
        defaultSellingPricePaise: 6000,
        baseUnit: BaseUnit.gram,
        stockBaseQuantity: 10000,
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
        sellingOptions: const [
          SellingOption(
            id: 'opt-primary',
            productId: 'prod-1',
            label: '1 kg',
            baseUnitsPerInputUnit: 1000,
            pricePaise: 6000,
            pricedBaseQuantity: 1000,
            sortOrder: 0,
            kind: SellingOptionKind.measured,
            isActive: true,
          ),
          SellingOption(
            id: 'opt-5kg',
            productId: 'prod-1',
            label: '5 kg bag',
            baseUnitsPerInputUnit: 5000,
            pricePaise: 29000,
            pricedBaseQuantity: 5000,
            sortOrder: 1,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
          SellingOption(
            id: 'opt-25kg',
            productId: 'prod-1',
            label: '25 kg sack',
            baseUnitsPerInputUnit: 25000,
            pricePaise: 140000,
            pricedBaseQuantity: 25000,
            sortOrder: 2,
            kind: SellingOptionKind.fixed,
            isActive: true,
          ),
        ],
      );

      // Suppose the user removes the first additional option ('opt-5kg'), leaving 'opt-primary' and 'opt-25kg'.
      final input = ProductFormInput(
        name: 'Rice',
        barcode: '',
        category: '',
        costPrice: '40',
        defaultSellingPrice: '60',
        baseUnit: BaseUnit.gram,
        openingStock: '10000',
        lowStockThreshold: '',
        sellingOptions: const [
          SellingOptionInput(
            id: 'opt-primary',
            label: '1 kg',
            baseUnitsPerInputUnit: '1000',
            price: '60',
            pricedBaseQuantity: '1000',
          ),
          SellingOptionInput(
            id: 'opt-25kg',
            label: '25 kg sack',
            baseUnitsPerInputUnit: '25000',
            price: '1400',
            pricedBaseQuantity: '25000',
          ),
        ],
      );

      await controller.updateProduct(existing: existingProduct, input: input);

      expect(repo.lastUpdated, isNotNull);
      final updatedOptions = repo.lastUpdated!.sellingOptions;
      expect(updatedOptions, hasLength(2));
      // Primary option keeps 'opt-primary'
      expect(updatedOptions[0].id, equals('opt-primary'));
      expect(updatedOptions[0].label, equals('1 kg'));
      expect(updatedOptions[0].sortOrder, equals(0));
      // The second option MUST keep 'opt-25kg' and not inherit 'opt-5kg'
      expect(updatedOptions[1].id, equals('opt-25kg'));
      expect(updatedOptions[1].label, equals('25 kg sack'));
      expect(updatedOptions[1].sortOrder, equals(1));
    });
  });
}
