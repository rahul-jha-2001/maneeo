import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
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
  ProductDraft? lastCreated;
  String? lastCreateKey;
  StockAdjustment? lastAdjustment;
  String? lastAdjustKey;
  String? lastReceiveProductId;
  StockReceipt? lastReceipt;
  String? lastReceiveKey;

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
    lastCreated = draft;
    lastCreateKey = idempotencyKey;
    return Product(
      id: 'prod-new',
      name: draft.name,
      barcode: draft.barcode,
      category: draft.category,
      costPricePaise: draft.costPricePaise,
      costBasisBaseQuantity: draft.costBasisBaseQuantity,
      defaultSellingPricePaise: draft.defaultSellingPricePaise,
      baseUnit: draft.baseUnit,
      stockBaseQuantity: draft.openingStockBaseQuantity,
      lowStockThresholdBaseQuantity: draft.lowStockThresholdBaseQuantity,
      sellingOptions: [
        for (var i = 0; i < draft.sellingOptions.length; i++)
          SellingOption(
            id: draft.sellingOptions[i].id ?? 'opt-$i',
            productId: 'prod-new',
            label: draft.sellingOptions[i].label,
            baseUnitsPerInputUnit:
                draft.sellingOptions[i].baseUnitsPerInputUnit,
            pricePaise: draft.sellingOptions[i].pricePaise,
            pricedBaseQuantity: draft.sellingOptions[i].pricedBaseQuantity,
            sortOrder: i,
            kind: draft.sellingOptions[i].kind,
            isActive: true,
            barcode: draft.sellingOptions[i].barcode,
          ),
      ],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
  }

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) async {
    lastAdjustment = adjustment;
    lastAdjustKey = idempotencyKey;
    return Product(
      id: adjustment.productId,
      name: 'Adjusted Product',
      costPricePaise: 1000,
      defaultSellingPricePaise: 2000,
      baseUnit: BaseUnit.piece,
      stockBaseQuantity: adjustment.deltaBaseQuantity,
      sellingOptions: const [],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
  }

  @override
  Future<Product?> findByBarcode(String barcode) async => null;

  @override
  Future<Product?> getById(String id) async => null;

  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) => throw UnimplementedError('changeBarcode');

  @override
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('deactivateProduct');

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('restoreProduct');

  @override
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  }) => throw UnimplementedError('permanentlyDeleteUnusedProduct');

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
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
  }) async {
    lastReceiveProductId = productId;
    lastReceipt = receipt;
    lastReceiveKey = idempotencyKey;
    return Product(
      id: productId,
      name: 'Received Product',
      costPricePaise: 1000,
      defaultSellingPricePaise: 2000,
      baseUnit: BaseUnit.piece,
      stockBaseQuantity: 100,
      sellingOptions: const [],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );
  }
}

void main() {
  group('InventoryController option identity & mutation', () {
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
        costBasisBaseQuantity: 1000,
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

      final input = ProductFormInput(
        name: 'Rice',
        barcode: '',
        category: '',
        costPrice: '40',
        costBasisBaseQuantity: 1000,
        defaultSellingPrice: '60',
        baseUnit: BaseUnit.gram,
        lowStockThresholdBaseQuantity: null,
        sellingOptions: const [
          SellingOptionInput(
            id: 'opt-primary',
            label: '1 kg',
            baseUnitsPerInputUnit: 1000,
            price: '60',
            pricedBaseQuantity: 1000,
            kind: SellingOptionKind.measured,
            barcode: null,
          ),
          SellingOptionInput(
            id: 'opt-25kg',
            label: '25 kg sack',
            baseUnitsPerInputUnit: 25000,
            price: '1400',
            pricedBaseQuantity: 25000,
            kind: SellingOptionKind.fixed,
            barcode: '890123456789',
          ),
        ],
        selectedImagePath: null,
        catalogEntryId: null,
      );

      await controller.updateProduct(existing: existingProduct, input: input);

      expect(repo.lastUpdated, isNotNull);
      final updatedOptions = repo.lastUpdated!.sellingOptions;
      expect(updatedOptions, hasLength(2));
      // Primary option keeps 'opt-primary'
      expect(updatedOptions[0].id, equals('opt-primary'));
      expect(updatedOptions[0].label, equals('1 kg'));
      expect(updatedOptions[0].sortOrder, equals(0));
      expect(updatedOptions[0].kind, equals(SellingOptionKind.measured));
      // The second option MUST keep 'opt-25kg' and not inherit 'opt-5kg'
      expect(updatedOptions[1].id, equals('opt-25kg'));
      expect(updatedOptions[1].label, equals('25 kg sack'));
      expect(updatedOptions[1].sortOrder, equals(1));
      expect(updatedOptions[1].kind, equals(SellingOptionKind.fixed));
      expect(updatedOptions[1].barcode, equals('890123456789'));
    });

    test('createProduct sends zero opening stock, cost basis, provenance, and active options with kind and barcode', () async {
      final repo = _CaptureRepository();
      var invalidations = 0;
      final controller = InventoryController(
        repository: repo,
        imageStore: _FakeImageStore(),
        invalidateProducts: () => invalidations++,
      );

      final input = ProductFormInput(
        name: 'Garam Masala',
        barcode: '890999',
        category: 'Spices',
        costPrice: '45.50',
        costBasisBaseQuantity: 100,
        defaultSellingPrice: '60',
        baseUnit: BaseUnit.gram,
        lowStockThresholdBaseQuantity: 500,
        catalogEntryId: 'cat-spices-99',
        selectedImagePath: null,
        sellingOptions: const [
          SellingOptionInput(
            id: null,
            label: '100 g pack',
            baseUnitsPerInputUnit: 100,
            price: '60',
            pricedBaseQuantity: 100,
            kind: SellingOptionKind.fixed,
            barcode: '890999-pack',
          ),
        ],
      );

      await controller.createProduct(input);

      expect(repo.lastCreated, isNotNull);
      final draft = repo.lastCreated!;
      expect(draft.name, 'Garam Masala');
      expect(draft.barcode, '890999');
      expect(draft.category, 'Spices');
      expect(draft.costPricePaise, 4550);
      expect(draft.costBasisBaseQuantity, 100);
      expect(draft.defaultSellingPricePaise, 6000);
      expect(draft.baseUnit, BaseUnit.gram);
      expect(draft.openingStockBaseQuantity, 0); // Must ALWAYS be zero
      expect(draft.lowStockThresholdBaseQuantity, 500);
      expect(draft.catalogEntryId, 'cat-spices-99');
      expect(draft.sellingOptions, hasLength(1));
      expect(draft.sellingOptions[0].label, '100 g pack');
      expect(draft.sellingOptions[0].kind, SellingOptionKind.fixed);
      expect(draft.sellingOptions[0].barcode, '890999-pack');
    });

    test(
      'productMutationIdentity is deterministic and rotates when basis changes',
      () {
        final controller = InventoryController(
          repository: _CaptureRepository(),
          imageStore: _FakeImageStore(),
          invalidateProducts: () {},
        );

        const inputA = ProductFormInput(
          name: 'Sugar',
          barcode: '',
          category: '',
          costPrice: '40',
          costBasisBaseQuantity: 1000,
          defaultSellingPrice: '50',
          baseUnit: BaseUnit.gram,
          lowStockThresholdBaseQuantity: null,
          catalogEntryId: 'cat-sugar',
          selectedImagePath: null,
          sellingOptions: [
            SellingOptionInput(
              id: 'opt-1',
              label: '1 kg',
              baseUnitsPerInputUnit: 1000,
              price: '50',
              pricedBaseQuantity: 1000,
              kind: SellingOptionKind.measured,
              barcode: null,
            ),
          ],
        );

        const inputAIdentical = ProductFormInput(
          name: 'Sugar',
          barcode: '',
          category: '',
          costPrice: '40',
          costBasisBaseQuantity: 1000,
          defaultSellingPrice: '50',
          baseUnit: BaseUnit.gram,
          lowStockThresholdBaseQuantity: null,
          catalogEntryId: 'cat-sugar',
          selectedImagePath: null,
          sellingOptions: [
            SellingOptionInput(
              id: 'opt-1',
              label: '1 kg',
              baseUnitsPerInputUnit: 1000,
              price: '50',
              pricedBaseQuantity: 1000,
              kind: SellingOptionKind.measured,
              barcode: null,
            ),
          ],
        );

        const inputBChangedBasis = ProductFormInput(
          name: 'Sugar',
          barcode: '',
          category: '',
          costPrice: '40',
          costBasisBaseQuantity: 5000, // Changed from 1000
          defaultSellingPrice: '50',
          baseUnit: BaseUnit.gram,
          lowStockThresholdBaseQuantity: null,
          catalogEntryId: 'cat-sugar',
          selectedImagePath: null,
          sellingOptions: [
            SellingOptionInput(
              id: 'opt-1',
              label: '1 kg',
              baseUnitsPerInputUnit: 1000,
              price: '50',
              pricedBaseQuantity: 1000,
              kind: SellingOptionKind.measured,
              barcode: null,
            ),
          ],
        );

        final keyA1 = controller.productMutationIdentity(input: inputA);
        final keyA2 = controller.productMutationIdentity(
          input: inputAIdentical,
        );
        final keyB = controller.productMutationIdentity(
          input: inputBChangedBasis,
        );

        expect(keyA1, equals(keyA2));
        expect(keyA1, isNot(equals(keyB)));
      },
    );

    group('receiveStock', () {
      test('forwards PackStockReceipt unchanged without client base delta, forwards key, and invalidates', () async {
        final repo = _CaptureRepository();
        var invalidated = false;
        final controller = InventoryController(
          repository: repo,
          imageStore: _FakeImageStore(),
          invalidateProducts: () => invalidated = true,
        );

        const receipt = PackStockReceipt(
          sellingOptionId: 'opt-sack-1',
          packCount: 3,
          totalCostPaise: 45000,
          sellingPricePaise: 50000,
        );

        await controller.receiveStock(
          productId: 'prod-rice',
          receipt: receipt,
          idempotencyKey: 'idemp-recv-1',
        );

        expect(repo.lastReceiveProductId, 'prod-rice');
        expect(repo.lastReceipt, equals(receipt));
        expect(repo.lastReceiveKey, 'idemp-recv-1');
        expect(invalidated, isTrue);
      });

      test('forwards CustomStockReceipt unchanged without client base delta, forwards key, and invalidates', () async {
        final repo = _CaptureRepository();
        var invalidated = false;
        final controller = InventoryController(
          repository: repo,
          imageStore: _FakeImageStore(),
          invalidateProducts: () => invalidated = true,
        );

        const receipt = CustomStockReceipt(
          inputQuantity: '7.5',
          inputUnit: ReceiptInputUnit.kilogram,
          totalCostPaise: 31500,
          sellingPricePaise: 42000,
        );

        await controller.receiveStock(
          productId: 'prod-flour',
          receipt: receipt,
          idempotencyKey: 'idemp-recv-2',
        );

        expect(repo.lastReceiveProductId, 'prod-flour');
        expect(repo.lastReceipt, equals(receipt));
        expect(repo.lastReceiveKey, 'idemp-recv-2');
        expect(invalidated, isTrue);
      });
    });

    group('correctStock', () {
      test('rejects zero quantity with ValidationException', () async {
        final repo = _CaptureRepository();
        final controller = InventoryController(
          repository: repo,
          imageStore: _FakeImageStore(),
          invalidateProducts: () {},
        );

        expect(
          () => controller.correctStock(
            productId: 'prod-oil',
            signedBaseQuantity: 0,
            reason: 'Audit correction',
            idempotencyKey: 'idemp-corr-0',
          ),
          throwsA(isA<ValidationException>()),
        );
        expect(repo.lastAdjustment, isNull);
      });

      test('rejects blank reason with ValidationException', () async {
        final repo = _CaptureRepository();
        final controller = InventoryController(
          repository: repo,
          imageStore: _FakeImageStore(),
          invalidateProducts: () {},
        );

        expect(
          () => controller.correctStock(
            productId: 'prod-oil',
            signedBaseQuantity: -500,
            reason: '   ',
            idempotencyKey: 'idemp-corr-1',
          ),
          throwsA(isA<ValidationException>()),
        );
        expect(repo.lastAdjustment, isNull);
      });

      test('forwards signedBaseQuantity with type correction, forwards key, and invalidates', () async {
        final repo = _CaptureRepository();
        var invalidated = false;
        final controller = InventoryController(
          repository: repo,
          imageStore: _FakeImageStore(),
          invalidateProducts: () => invalidated = true,
        );

        await controller.correctStock(
          productId: 'prod-oil',
          signedBaseQuantity: -1500,
          reason: 'Spillage during shelf restocking',
          idempotencyKey: 'idemp-corr-2',
        );

        expect(repo.lastAdjustment, isNotNull);
        expect(repo.lastAdjustment!.productId, 'prod-oil');
        expect(repo.lastAdjustment!.deltaBaseQuantity, -1500);
        expect(repo.lastAdjustment!.type, StockTransactionType.correction);
        expect(repo.lastAdjustment!.reason, 'Spillage during shelf restocking');
        expect(repo.lastAdjustKey, 'idemp-corr-2');
        expect(invalidated, isTrue);
      });
    });
  });
}
