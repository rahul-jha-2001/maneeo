import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/data/billing_catalog_reader.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';

void main() {
  late AppDatabase database;
  late DriftBillingCatalogReader reader;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    reader = DriftBillingCatalogReader(database);
  });

  tearDown(() => database.close());

  test('a normalized product barcode resolves the product', () async {
    await _seedProduct(database, id: 'p-rice', barcode: '890123', name: 'Rice');

    final resolution = await reader.resolveBarcode('  890123  ');

    expect(resolution, isA<StoreAssignmentResolution>());
    final assignment = resolution as StoreAssignmentResolution;
    expect(assignment.product.id, 'p-rice');
    expect(assignment.sellingOptionId, isNull);
    expect(assignment.product.version, 1);

    expect(await reader.resolveBarcode('   '), isA<UnknownBarcodeResolution>());
    expect(
      await reader.resolveBarcode('missing'),
      isA<UnknownBarcodeResolution>(),
    );
  });

  test('a fixed-option barcode resolves the exact option', () async {
    await _seedProduct(
      database,
      id: 'p-cake',
      barcode: 'cake-code',
      name: 'Cake',
      options: const [
        _SeedOption(
          id: 'opt-slice',
          label: 'Slice',
          baseUnitsPerInputUnit: 1,
          pricePaise: 1000,
          pricedBaseQuantity: 1,
          sortOrder: 0,
          kind: SellingOptionKind.measured,
        ),
        _SeedOption(
          id: 'opt-box',
          label: 'Box of 6',
          baseUnitsPerInputUnit: 6,
          pricePaise: 5000,
          pricedBaseQuantity: 6,
          sortOrder: 1,
          kind: SellingOptionKind.fixed,
          barcode: 'box-code',
        ),
      ],
    );

    final resolution = await reader.resolveBarcode('box-code');

    expect(resolution, isA<StoreAssignmentResolution>());
    final assignment = resolution as StoreAssignmentResolution;
    expect(assignment.product.id, 'p-cake');
    expect(assignment.sellingOptionId, 'opt-box');
    expect(assignment.product.sellingOptions, hasLength(2));
  });

  test('measured and barcode-less products are searchable by name and inactive '
      'ones are hidden from search', () async {
    await _seedProduct(
      database,
      id: 'p-sweets',
      name: 'Loose Sweets',
      options: const [
        _SeedOption(
          id: 'opt-sweets',
          label: 'per kg',
          baseUnitsPerInputUnit: 1000,
          pricePaise: 6000,
          pricedBaseQuantity: 1000,
          sortOrder: 0,
          kind: SellingOptionKind.measured,
        ),
      ],
    );
    await _seedProduct(
      database,
      id: 'p-soap',
      barcode: 'soap-code',
      name: 'Soap',
    );
    await _seedProduct(
      database,
      id: 'p-retired',
      name: 'Retired Sweets',
      isActive: false,
      deactivatedAt: DateTime.utc(2026, 10, 1),
    );

    final sweetSearch = await reader.search('sweet');
    expect(sweetSearch.map((p) => p.id), ['p-sweets']);

    final all = await reader.search('');
    expect(all.map((p) => p.id), ['p-sweets', 'p-soap']);

    expect(await reader.search('nothing'), isEmpty);
  });

  test('an inactive product resolution preserves lifecycle info', () async {
    final deactivatedAt = DateTime.utc(2026, 10, 5);
    await _seedProduct(
      database,
      id: 'p-pie',
      barcode: 'pie-code',
      name: 'Choco Pie',
      isActive: false,
      deactivatedAt: deactivatedAt,
    );

    final resolution = await reader.resolveBarcode('pie-code');

    expect(resolution, isA<InactiveProductResolution>());
    final inactive = resolution as InactiveProductResolution;
    expect(inactive.product.id, 'p-pie');
    expect(inactive.product.isActive, isFalse);
    expect(inactive.product.deactivatedAt, isNotNull);
  });

  test('an inactive option resolution preserves lifecycle info', () async {
    await _seedProduct(
      database,
      id: 'p-pie',
      barcode: 'pie-code',
      name: 'Choco Pie',
      options: const [
        _SeedOption(
          id: 'opt-single',
          label: 'Single pie',
          baseUnitsPerInputUnit: 1,
          pricePaise: 1500,
          pricedBaseQuantity: 1,
          sortOrder: 0,
          kind: SellingOptionKind.fixed,
        ),
        _SeedOption(
          id: 'opt-box',
          label: 'Box of 12',
          baseUnitsPerInputUnit: 12,
          pricePaise: 16000,
          pricedBaseQuantity: 12,
          sortOrder: 1,
          kind: SellingOptionKind.fixed,
          barcode: 'box-code',
          isActive: false,
        ),
      ],
    );

    final resolution = await reader.resolveBarcode('box-code');

    expect(resolution, isA<InactiveOptionResolution>());
    final inactive = resolution as InactiveOptionResolution;
    expect(inactive.product.id, 'p-pie');
    expect(inactive.sellingOptionId, 'opt-box');
    final retired = inactive.product.retiredSellingOptions.single;
    expect(retired.id, 'opt-box');
    expect(retired.isActive, isFalse);
  });

  test('local lookup never builds or calls the HTTP client', () async {
    await _seedProduct(database, id: 'p-rice', barcode: '890123', name: 'Rice');

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        apiClientProvider.overrideWith(
          (ref) => throw StateError('the HTTP client must not be built'),
        ),
      ],
    );
    addTearDown(container.dispose);

    final local = container.read(billingCatalogReaderProvider);
    expect(local, isA<DriftBillingCatalogReader>());
    expect(await local.getById('p-rice'), isNotNull);
    expect(await local.search(''), hasLength(1));
    expect(
      await local.resolveBarcode('890123'),
      isA<StoreAssignmentResolution>(),
    );
  });

  test(
    'Billing reads through the local reader while Inventory stays remote',
    () async {
      await _seedProduct(
        database,
        id: 'p-rice',
        barcode: 'prod-code',
        name: 'Rice',
        options: const [
          _SeedOption(
            id: 'opt-loose',
            label: 'Loose',
            baseUnitsPerInputUnit: 1000,
            pricePaise: 6000,
            pricedBaseQuantity: 1000,
            sortOrder: 0,
            kind: SellingOptionKind.measured,
          ),
        ],
      );
      final remote = _ThrowingProductRepository();
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          productRepositoryProvider.overrideWithValue(remote),
          billingRepositoryProvider.overrideWithValue(
            _SingleDraftBillingRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(billingCatalogReaderProvider),
        isA<DriftBillingCatalogReader>(),
      );

      // Billing controller resolves barcodes locally even though the remote
      // product repository throws for every operation.
      final billing = container.read(billingControllerProvider);
      expect(
        await billing.resolveBarcode('prod-code'),
        isA<StoreAssignmentResolution>(),
      );
      expect(
        await billing.resolveBarcode('unknown'),
        isA<UnknownBarcodeResolution>(),
      );

      // Search suggestion source is local too.
      final results = await container.read(
        billingProductSearchProvider('').future,
      );
      expect(results.single.id, 'p-rice');

      // Billing workspace scanning resolves through the reader.
      final workspace = container.read(
        billingWorkspaceControllerProvider.notifier,
      );
      await workspace.loadInitial();
      final scan = await workspace.acceptDetection('prod-code');
      expect(scan, isA<ScanResolutionNeedsQuantity>());

      // Inventory still receives the remote repository and calls it.
      expect(
        container.read(inventoryControllerProvider).repository,
        same(remote),
      );
      await expectLater(
        container.read(inventoryProductsProvider('').future),
        throwsA(isA<StateError>()),
      );
      expect(remote.listProductsCalls, greaterThan(0));
    },
  );
}

Future<void> _seedProduct(
  AppDatabase database, {
  required String id,
  required String name,
  String? barcode,
  bool isActive = true,
  DateTime? deactivatedAt,
  int version = 1,
  String baseUnit = 'piece',
  List<_SeedOption> options = const [],
}) async {
  final now = DateTime.utc(2026, 10, 17);
  await database
      .into(database.products)
      .insert(
        ProductsCompanion.insert(
          id: id,
          barcode: Value(barcode),
          name: name,
          costPricePaise: 100,
          defaultSellingPricePaise: 120,
          baseUnit: baseUnit,
          stockBaseQuantity: const Value(0),
          isActive: Value(isActive),
          deactivatedAt: Value(deactivatedAt),
          createdAt: now,
          updatedAt: now,
          version: Value(version),
        ),
      );
  for (final option in options) {
    await database
        .into(database.sellingOptions)
        .insert(
          SellingOptionsCompanion.insert(
            id: option.id,
            productId: id,
            label: option.label,
            baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
            pricePaise: option.pricePaise,
            pricedBaseQuantity: option.pricedBaseQuantity,
            sortOrder: option.sortOrder,
            kind: Value(option.kind.name),
            isActive: Value(option.isActive),
            barcode: Value(option.barcode),
            version: Value(option.version),
          ),
        );
  }
}

class _SeedOption {
  const _SeedOption({
    required this.id,
    required this.label,
    required this.baseUnitsPerInputUnit,
    required this.pricePaise,
    required this.pricedBaseQuantity,
    required this.sortOrder,
    required this.kind,
    this.barcode,
    this.isActive = true,
  });

  final String id;
  final String label;
  final int baseUnitsPerInputUnit;
  final int pricePaise;
  final int pricedBaseQuantity;
  final int sortOrder;
  final SellingOptionKind kind;
  final String? barcode;
  final bool isActive;
  final int version = 1;
}

class _ThrowingProductRepository implements ProductRepository {
  int listProductsCalls = 0;

  @override
  Future<List<Product>> listProducts({
    String query = '',
    int limit = 50,
    int offset = 0,
    ProductListStatus status = ProductListStatus.active,
  }) async {
    listProductsCalls++;
    throw StateError('Inventory must keep using the remote repository');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Billing must not call the remote product repository '
    '(${invocation.memberName})',
  );
}

class _SingleDraftBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  final Bill _draft = Bill(
    id: 'draft-1',
    number: 1,
    status: BillStatus.draft,
    version: 1,
    lines: const [],
    createdAt: DateTime.utc(2026, 10, 17),
    updatedAt: DateTime.utc(2026, 10, 17),
  );

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      BillPage(items: [_draft]);

  @override
  Future<Bill?> getById(String billId) async =>
      billId == _draft.id ? _draft : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
