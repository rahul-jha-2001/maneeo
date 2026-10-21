import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/storage/product_image_store.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/billing/application/checkout_controller.dart';
import 'package:unknown/features/billing/data/billing_catalog_reader.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/data/payment_profile_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/application/photo_quality.dart';
import 'package:unknown/features/inventory/application/product_photos_controller.dart';
import 'package:unknown/features/inventory/data/product_image_repository.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/domain/product_image.dart';
import 'package:unknown/features/sync/application/sync_providers.dart';
import 'package:unknown/features/sync/data/sync_cache.dart';
import 'package:unknown/features/sync/data/sync_repository.dart';
import 'package:unknown/features/sync/domain/sync_models.dart';

// --- Domain fixtures --------------------------------------------------------

SyncManifest _manifest({
  String storeId = 'store-1',
  int catalog = 1,
  int stock = 1,
  int embedding = 1,
  String modelId = 'm1',
  int dimension = 2,
}) => SyncManifest(
  storeId: storeId,
  catalogRevision: catalog,
  stockRevision: stock,
  embeddingRevision: embedding,
  embeddingModel: SyncEmbeddingModel(
    id: modelId,
    dimension: dimension,
    encoding: EmbeddingEncoding.float32LeBase64,
  ),
  generatedAt: DateTime.utc(2026, 1, 1),
);

CatalogSnapshot _catalogSnapshot({int revision = 1}) => CatalogSnapshot(
  storeId: 'store-1',
  revision: revision,
  products: [
    CatalogProduct(
      id: 'p1',
      name: 'Rice',
      baseUnit: BaseUnit.piece,
      costPricePaise: 100,
      defaultSellingPricePaise: 200,
      sellingOptions: const [],
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      version: 1,
      isActive: true,
    ),
  ],
);

StockSnapshot _stockSnapshot({int revision = 1}) => StockSnapshot(
  storeId: 'store-1',
  revision: revision,
  items: [
    StockItem(
      productId: 'p1',
      stockBaseQuantity: 5,
      productVersion: 1,
      updatedAt: DateTime.utc(2026, 1, 1),
    ),
  ],
);

EmbeddingSnapshot _embeddingSnapshot({int revision = 1}) => EmbeddingSnapshot(
  storeId: 'store-1',
  revision: revision,
  modelId: 'm1',
  dimension: 2,
  encoding: EmbeddingEncoding.float32LeBase64,
  items: [
    EmbeddingItem(imageId: 'i1', productId: 'p1', vectorBytes: Uint8List(8)),
  ],
);

// --- Test doubles -----------------------------------------------------------

class _FakeSessionController extends SessionController {
  @override
  int get sessionEpoch => 0;

  @override
  SessionState build() => const SessionSignedOut();
}

class _FakeSyncRepository implements SyncRepository {
  SyncManifest? manifest;
  Object? manifestError;
  Completer<void>? manifestGate;
  Completer<void>? manifestRequested;
  int manifestCalls = 0;

  @override
  Future<SyncManifest> getManifest({required String expectedStoreId}) async {
    manifestCalls++;
    manifestRequested?.complete();
    if (manifestGate != null) await manifestGate!.future;
    if (manifestError != null) throw manifestError!;
    return manifest!;
  }

  @override
  Future<CatalogSnapshot> getCatalog({required String expectedStoreId}) async =>
      _catalogSnapshot();

  @override
  Future<StockSnapshot> getStock({required String expectedStoreId}) async =>
      _stockSnapshot();

  @override
  Future<EmbeddingSnapshot> getEmbeddings({
    required String expectedStoreId,
    int? expectedDimension,
  }) async => _embeddingSnapshot();
}

// --- Inventory fixtures -----------------------------------------------------

class _FakeImageStore extends ProductImageStore {
  @override
  Future<String> persistSelected(String sourcePath) async => sourcePath;
}

class _FakeProductRepository implements ProductRepository {
  Object? createError;
  Object? updateError;
  Object? receiveError;
  Object? adjustError;

  @override
  Future<Product> createProduct(
    ProductDraft draft, {
    String? idempotencyKey,
  }) async {
    if (createError != null) throw createError!;
    return _product(id: 'p-new');
  }

  @override
  Future<Product> updateProduct(
    Product product, {
    String? idempotencyKey,
  }) async {
    if (updateError != null) throw updateError!;
    return product;
  }

  @override
  Future<Product> receiveStock({
    required String productId,
    required StockReceipt receipt,
    required String idempotencyKey,
  }) async {
    if (receiveError != null) throw receiveError!;
    return _product(id: productId, stock: 99);
  }

  @override
  Future<Product> adjustStock(
    StockAdjustment adjustment, {
    String? idempotencyKey,
  }) async {
    if (adjustError != null) throw adjustError!;
    return _product(id: adjustment.productId);
  }

  @override
  Future<Product> deactivateProduct(
    Product product, {
    required String idempotencyKey,
  }) async => product.copyWith(isActive: false);

  @override
  Future<Product> restoreProduct(
    Product product, {
    required String idempotencyKey,
  }) async => product.copyWith(isActive: true);

  @override
  Future<Product> changeBarcode(
    Product product, {
    String? sellingOptionId,
    required String? code,
    required String idempotencyKey,
  }) async => product.copyWith(barcode: code);

  @override
  Future<void> permanentlyDeleteUnusedProduct(
    Product product, {
    required String idempotencyKey,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Product _product({
  String id = 'prod-1',
  String? barcode,
  int stock = 10,
  bool isActive = true,
  List<SellingOption> options = const [],
}) => Product(
  id: id,
  barcode: barcode,
  name: 'Rice',
  costPricePaise: 1000,
  defaultSellingPricePaise: 2000,
  baseUnit: BaseUnit.piece,
  stockBaseQuantity: stock,
  sellingOptions: options,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
  isActive: isActive,
);

SellingOption _option({String id = 'o1', String? barcode}) => SellingOption(
  id: id,
  productId: 'prod-1',
  label: 'Piece',
  baseUnitsPerInputUnit: 1,
  pricePaise: 2000,
  pricedBaseQuantity: 1,
  sortOrder: 0,
  kind: SellingOptionKind.fixed,
  isActive: true,
  barcode: barcode,
);

ProductFormInput _form({
  String name = 'Rice',
  String barcode = '',
  List<SellingOptionInput>? options,
}) => ProductFormInput(
  name: name,
  barcode: barcode,
  category: '',
  costPrice: '10',
  defaultSellingPrice: '20',
  baseUnit: BaseUnit.piece,
  lowStockThresholdBaseQuantity: null,
  sellingOptions:
      options ??
      const [
        SellingOptionInput(
          label: 'Piece',
          baseUnitsPerInputUnit: 1,
          price: '20',
          pricedBaseQuantity: 1,
          kind: SellingOptionKind.fixed,
        ),
      ],
  selectedImagePath: null,
  catalogEntryId: null,
);

// --- Photo fixtures ---------------------------------------------------------

class _FakeImageRepository implements ProductImageRepository {
  final deleted = <String>[];
  final reordered = <List<String>>[];
  Object? uploadError;
  Object? deleteError;
  Object? reorderError;
  int _nextId = 0;

  @override
  Future<List<ProductImageInfo>> list(String productId) async => const [];

  @override
  Future<ProductImageInfo> upload(String productId, Uint8List jpegBytes) async {
    if (uploadError != null) throw uploadError!;
    return ProductImageInfo(
      id: 'img-${_nextId++}',
      productId: productId,
      position: _nextId,
    );
  }

  @override
  Future<Uint8List> fetch(
    String productId,
    String imageId, {
    bool thumbnail = true,
  }) async => Uint8List(0);

  @override
  Future<List<ProductImageInfo>> reorder(
    String productId,
    List<String> orderedIds,
  ) async {
    if (reorderError != null) throw reorderError!;
    reordered.add(orderedIds);
    return [
      for (var i = 0; i < orderedIds.length; i++)
        ProductImageInfo(id: orderedIds[i], productId: productId, position: i),
    ];
  }

  @override
  Future<void> delete(String productId, String imageId) async {
    if (deleteError != null) throw deleteError!;
    deleted.add(imageId);
  }
}

// --- Billing fixtures -------------------------------------------------------

Bill _bill({
  String id = 'b-1',
  BillStatus status = BillStatus.draft,
  int version = 1,
}) => Bill(
  id: id,
  number: 1,
  status: status,
  version: version,
  lines: [
    BillLine(
      id: 'l-1',
      billId: id,
      productId: 'p-1',
      productName: 'Item 1',
      sellingOptionId: 'opt-1',
      sellingOptionLabel: 'piece',
      baseUnitsPerInputUnit: 1,
      baseQuantity: 1,
      unitPricePaise: 2500,
      pricedBaseQuantity: 1,
      lineTotalPaise: 2500,
      createdAt: DateTime.utc(2026, 10, 1),
      sellingOptionKind: SellingOptionKind.fixed,
      productBaseUnit: BaseUnit.piece,
    ),
  ],
  createdAt: DateTime.utc(2026, 10, 1),
  updatedAt: DateTime.utc(2026, 10, 1),
);

class _CheckoutBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  bool failNetwork = false;
  bool failConflict = false;
  bool failStock = false;
  int checkoutCalls = 0;

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    checkoutCalls++;
    if (failNetwork) throw const NetworkUnavailableException('offline');
    if (failConflict) throw const VersionConflictException('conflict');
    if (failStock) {
      throw const InsufficientStockException(
        'short',
        shortage: StockShortage(
          productId: 'p-1',
          availableBaseQuantity: 0,
          requiredBaseQuantity: 1,
        ),
      );
    }
    return _bill(id: billId, status: BillStatus.completed, version: 2);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubCustomerRepo implements CustomerRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubPaymentProfileRepo implements PaymentProfileRepository {
  @override
  Future<StorePaymentProfile> getProfile() async =>
      const StorePaymentProfile(version: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  int addLineCalls = 0;
  int updateLineCalls = 0;

  @override
  Future<Bill> getById(String billId) async => _bill(id: billId);

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async {
    addLineCalls++;
    return _bill(id: input.billId);
  }

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) async {
    updateLineCalls++;
    return _bill(id: billId, version: billVersion + 1);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubCatalogReader implements BillingCatalogReader {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AppDatabase db;
  late SyncCache cache;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();
    cache = SyncCache(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedCache() async {
    await cache.applyCatalog(_catalogSnapshot(), 'store-1');
    await cache.applyStock(_stockSnapshot(), 'store-1');
    await cache.applyEmbeddings(_embeddingSnapshot(), 'store-1');
  }

  ProviderContainer syncContainer(_FakeSyncRepository repo) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncRepositoryProvider.overrideWithValue(repo),
        sessionControllerProvider.overrideWith(_FakeSessionController.new),
      ],
    );
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-1');
    return container;
  }

  group('SyncController.invalidate', () {
    test(
      'marks the dataset stale, keeps cached rows, and runs a mutation check',
      () async {
        await seedCache();
        final repo = _FakeSyncRepository()
          ..manifest = _manifest()
          ..manifestGate = Completer<void>()
          ..manifestRequested = Completer<void>();
        final container = syncContainer(repo);
        addTearDown(container.dispose);

        final future = container
            .read(syncControllerProvider.notifier)
            .invalidate({SyncDataset.catalog});
        await repo.manifestRequested!.future;

        // The dataset is marked stale while the confirmation is in flight...
        expect(
          container.read(syncControllerProvider).staleDatasets,
          contains(SyncDataset.catalog),
        );
        // ...and the valid cached rows are untouched.
        expect(await db.select(db.products).get(), isNotEmpty);

        repo.manifestGate!.complete();
        await future;

        // A matching manifest confirms the dataset: rows remain, mark clears.
        expect(await db.select(db.products).get(), isNotEmpty);
        expect(container.read(syncControllerProvider).staleDatasets, isEmpty);
      },
    );

    test(
      'coalesces concurrent invalidations into one mutation check',
      () async {
        await seedCache();
        final repo = _FakeSyncRepository()
          ..manifest = _manifest()
          ..manifestGate = Completer<void>()
          ..manifestRequested = Completer<void>();
        final container = syncContainer(repo);
        addTearDown(container.dispose);

        final controller = container.read(syncControllerProvider.notifier);
        final first = controller.invalidate({SyncDataset.stock});
        final second = controller.invalidate({SyncDataset.catalog});
        await repo.manifestRequested!.future;
        await Future<void>.delayed(Duration.zero);

        expect(repo.manifestCalls, 1);

        repo.manifestGate!.complete();
        await Future.wait([first, second]);
        expect(repo.manifestCalls, 1);
      },
    );

    test('an empty dataset set schedules nothing', () async {
      final repo = _FakeSyncRepository()..manifest = _manifest();
      final container = syncContainer(repo);
      addTearDown(container.dispose);

      await container
          .read(syncControllerProvider.notifier)
          .invalidate(const <SyncDataset>{});

      expect(repo.manifestCalls, 0);
      expect(container.read(syncControllerProvider).staleDatasets, isEmpty);
    });

    test('a mutation invalidated mid-check stays stale afterwards', () async {
      await seedCache();
      final repo = _FakeSyncRepository()
        ..manifest = _manifest()
        ..manifestGate = Completer<void>()
        ..manifestRequested = Completer<void>();
      final container = syncContainer(repo);
      addTearDown(container.dispose);

      final controller = container.read(syncControllerProvider.notifier);
      final first = controller.invalidate({SyncDataset.catalog});
      await repo.manifestRequested!.future;

      // A newer mutation arrives while the first check is still in flight.
      final second = controller.invalidate({SyncDataset.stock});

      repo.manifestGate!.complete();
      await Future.wait([first, second]);

      // The in-flight check confirms the catalogue but must not clear the
      // stock mark raised after it started.
      expect(
        container.read(syncControllerProvider).staleDatasets,
        contains(SyncDataset.stock),
      );
    });

    test('a failed confirmation keeps the dataset marked stale', () async {
      await seedCache();
      final repo = _FakeSyncRepository()
        ..manifestError = const NetworkUnavailableException();
      final container = syncContainer(repo);
      addTearDown(container.dispose);

      await container.read(syncControllerProvider.notifier).invalidate({
        SyncDataset.stock,
      });

      expect(
        container.read(syncControllerProvider).staleDatasets,
        contains(SyncDataset.stock),
      );
      // Cache rows survive a failed confirmation.
      expect(await db.select(db.products).get(), isNotEmpty);
    });
  });

  group('InventoryController mutation -> dataset matrix', () {
    late _FakeProductRepository repo;
    late List<Set<SyncDataset>> recorded;

    InventoryController controller() => InventoryController(
      repository: repo,
      imageStore: _FakeImageStore(),
      invalidateProducts: () {},
      invalidateDatasets: recorded.add,
    );

    setUp(() {
      repo = _FakeProductRepository();
      recorded = <Set<SyncDataset>>[];
    });

    test('product create -> catalogue + stock', () async {
      await controller().createProduct(_form());
      expect(recorded.single, {SyncDataset.catalog, SyncDataset.stock});
    });

    test(
      'product edit -> catalogue only when recognition cannot change',
      () async {
        await controller().updateProduct(existing: _product(), input: _form());
        expect(recorded.single, {SyncDataset.catalog});
      },
    );

    test('selling-option/barcode change -> catalogue + embeddings', () async {
      final existing = _product(options: [_option(barcode: '111')]);
      await controller().updateProduct(
        existing: existing,
        input: _form(
          options: const [
            SellingOptionInput(
              label: 'Piece',
              baseUnitsPerInputUnit: 1,
              price: '20',
              pricedBaseQuantity: 1,
              kind: SellingOptionKind.fixed,
              barcode: '222',
            ),
          ],
        ),
      );
      expect(recorded.single, {SyncDataset.catalog, SyncDataset.embeddings});
    });

    test('product deactivate -> catalogue + embeddings', () async {
      await controller().deactivateProduct(_product(), idempotencyKey: 'k');
      expect(recorded.single, {SyncDataset.catalog, SyncDataset.embeddings});
    });

    test('product activate (restore) -> catalogue + embeddings', () async {
      await controller().restoreProduct(
        _product(isActive: false),
        idempotencyKey: 'k',
      );
      expect(recorded.single, {SyncDataset.catalog, SyncDataset.embeddings});
    });

    test('barcode change -> catalogue + embeddings', () async {
      await controller().changeBarcode(
        _product(),
        code: '999',
        idempotencyKey: 'k',
      );
      expect(recorded.single, {SyncDataset.catalog, SyncDataset.embeddings});
    });

    test('stock receipt -> stock', () async {
      await controller().receiveStock(
        productId: 'prod-1',
        receipt: const PackStockReceipt(
          sellingOptionId: 'o1',
          packCount: 1,
          totalCostPaise: 100,
          sellingPricePaise: 150,
        ),
        idempotencyKey: 'k',
      );
      expect(recorded.single, {SyncDataset.stock});
    });

    test('stock correction -> stock', () async {
      await controller().correctStock(
        productId: 'prod-1',
        signedBaseQuantity: 5,
        reason: 'Audit',
        idempotencyKey: 'k',
      );
      expect(recorded.single, {SyncDataset.stock});
    });

    test(
      'permanently deleting an unused product -> catalogue + embeddings',
      () async {
        await controller().permanentlyDeleteUnusedProduct(
          _product(),
          idempotencyKey: 'k',
        );
        expect(recorded.single, {SyncDataset.catalog, SyncDataset.embeddings});
      },
    );

    test('a validation failure invalidates nothing', () async {
      await expectLater(
        () => controller().createProduct(_form(name: '')),
        throwsA(isA<ValidationException>()),
      );
      expect(recorded, isEmpty);
    });

    test('a version conflict invalidates nothing', () async {
      repo.updateError = const VersionConflictException('conflict');
      await expectLater(
        () => controller().updateProduct(existing: _product(), input: _form()),
        throwsA(isA<VersionConflictException>()),
      );
      expect(recorded, isEmpty);
    });

    test('a network-ambiguous stock mutation invalidates nothing', () async {
      repo.receiveError = const NetworkUnavailableException('timeout');
      await expectLater(
        () => controller().receiveStock(
          productId: 'prod-1',
          receipt: const PackStockReceipt(
            sellingOptionId: 'o1',
            packCount: 1,
            totalCostPaise: 100,
            sellingPricePaise: 150,
          ),
          idempotencyKey: 'k',
        ),
        throwsA(isA<NetworkUnavailableException>()),
      );
      expect(recorded, isEmpty);
    });
  });

  group('ProductPhotosController mutation -> dataset matrix', () {
    late _FakeImageRepository repo;
    late List<Set<SyncDataset>> recorded;

    ProductPhotosController makeController() => ProductPhotosController(
      repository: repo,
      productId: 'p1',
      assess: (_) async => const PhotoAssessment({}),
      prepare: (bytes) async => bytes,
      invalidateDatasets: recorded.add,
    );

    setUp(() {
      repo = _FakeImageRepository();
      recorded = <Set<SyncDataset>>[];
    });

    test('image upload -> catalogue + embeddings', () async {
      final controller = makeController();
      await controller.add(Uint8List.fromList([1, 2, 3]));

      expect(recorded.single, {SyncDataset.catalog, SyncDataset.embeddings});
    });

    test('image delete -> catalogue + embeddings', () async {
      final controller = makeController();
      await controller.add(Uint8List.fromList([1, 2, 3]));
      final slot = controller.slots.single;

      await controller.remove(slot);

      expect(recorded.last, {SyncDataset.catalog, SyncDataset.embeddings});
      expect(repo.deleted, ['img-0']);
    });

    test('image reorder -> catalogue only', () async {
      final controller = makeController();
      await controller.add(Uint8List.fromList([1, 2, 3]));
      await controller.add(Uint8List.fromList([4, 5, 6]));

      final reordered = await controller.makePrimary(controller.slots[1]);
      expect(reordered, isTrue);
      expect(recorded.last, {SyncDataset.catalog});
    });

    test('a failed upload invalidates nothing', () async {
      repo.uploadError = Exception('upload failed');
      final controller = makeController();
      await controller.add(Uint8List.fromList([1, 2, 3]));

      expect(recorded, isEmpty);
      expect(controller.slots.single.status, PhotoSlotStatus.failed);
    });

    test('a failed delete invalidates nothing', () async {
      final controller = makeController();
      await controller.add(Uint8List.fromList([1, 2, 3]));
      final slot = controller.slots.single;
      recorded.clear();
      repo.deleteError = Exception('delete failed');

      await controller.remove(slot);

      expect(recorded, isEmpty);
      expect(controller.slots, hasLength(1));
    });

    test('a failed reorder invalidates nothing', () async {
      final controller = makeController();
      await controller.add(Uint8List.fromList([1, 2, 3]));
      await controller.add(Uint8List.fromList([4, 5, 6]));
      recorded.clear();
      repo.reorderError = Exception('reorder failed');

      final reordered = await controller.makePrimary(controller.slots[1]);

      expect(reordered, isFalse);
      expect(recorded, isEmpty);
    });
  });

  group('CheckoutController mutation -> dataset matrix', () {
    late _CheckoutBillingRepo billingRepo;
    late List<Set<SyncDataset>> recorded;
    late ProviderContainer container;
    late CheckoutController controller;

    setUp(() {
      billingRepo = _CheckoutBillingRepo();
      recorded = <Set<SyncDataset>>[];
      container = ProviderContainer(
        overrides: [
          checkoutControllerProvider.overrideWith(
            () => CheckoutController(
              billingRepository: billingRepo,
              customerRepository: _StubCustomerRepo(),
              paymentProfileRepository: _StubPaymentProfileRepo(),
              invalidateDatasets: recorded.add,
            ),
          ),
        ],
      );
      controller = container.read(checkoutControllerProvider.notifier);
    });

    tearDown(() => container.dispose());

    test('a confirmed checkout -> stock', () async {
      await controller.open(_bill());
      controller.selectCash();
      await controller.submit();

      expect(billingRepo.checkoutCalls, 1);
      expect(recorded.single, {SyncDataset.stock});
    });

    test('a network-ambiguous checkout invalidates nothing', () async {
      billingRepo.failNetwork = true;
      await controller.open(_bill());
      controller.selectCash();
      await controller.submit();

      expect(recorded, isEmpty);
    });

    test('a version conflict invalidates nothing', () async {
      billingRepo.failConflict = true;
      await controller.open(_bill());
      controller.selectCash();
      await controller.submit();

      expect(recorded, isEmpty);
    });

    test('an insufficient-stock refusal invalidates nothing', () async {
      billingRepo.failStock = true;
      await controller.open(_bill());
      controller.selectCash();
      await controller.submit();

      expect(recorded, isEmpty);
    });
  });

  group('BillingController bill lines -> no dataset', () {
    test('adding and editing a bill line invalidates nothing', () async {
      final billingRepo = _FakeBillingRepository();
      final recorded = <Set<SyncDataset>>[];
      final container = ProviderContainer(
        overrides: [
          billingRepositoryProvider.overrideWithValue(billingRepo),
          billingCatalogReaderProvider.overrideWithValue(_StubCatalogReader()),
          syncDatasetInvalidationProvider.overrideWithValue(recorded.add),
        ],
      );
      addTearDown(container.dispose);
      final billing = container.read(billingControllerProvider);

      await billing.addProduct(
        billId: 'b-1',
        product: _product(id: 'p-1'),
        sellingOption: _option(),
        quantityInput: '1',
      );
      await billing.updateLineQuantity(
        billId: 'b-1',
        lineId: 'l-1',
        baseQuantity: 2,
      );

      expect(billingRepo.addLineCalls, 1);
      expect(billingRepo.updateLineCalls, 1);
      expect(recorded, isEmpty);
    });
  });
}
