import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/sync/data/sync_cache.dart';
import 'package:unknown/features/sync/domain/sync_models.dart';

CatalogSellingOption option({
  required String id,
  required String productId,
  String label = 'Standard',
  SellingOptionKind kind = SellingOptionKind.fixed,
  int baseUnitsPerInputUnit = 1,
  int pricePaise = 1000,
  int pricedBaseQuantity = 1,
  int sortOrder = 0,
  int version = 1,
  bool isActive = true,
  String? barcode,
}) => CatalogSellingOption(
  id: id,
  productId: productId,
  label: label,
  kind: kind,
  baseUnitsPerInputUnit: baseUnitsPerInputUnit,
  pricePaise: pricePaise,
  pricedBaseQuantity: pricedBaseQuantity,
  sortOrder: sortOrder,
  version: version,
  isActive: isActive,
  barcode: barcode,
);

CatalogProduct product({
  required String id,
  String name = 'Rice',
  BaseUnit baseUnit = BaseUnit.gram,
  int costPricePaise = 120000,
  int defaultSellingPricePaise = 140000,
  List<CatalogSellingOption> sellingOptions = const [],
  DateTime? createdAt,
  DateTime? updatedAt,
  int version = 8,
  bool isActive = true,
  String? barcode,
  String? category = 'Staples',
  int? costBasisBaseQuantity = 25000,
  int? lowStockThresholdBaseQuantity = 5000,
  DateTime? deactivatedAt,
}) => CatalogProduct(
  id: id,
  name: name,
  baseUnit: baseUnit,
  costPricePaise: costPricePaise,
  defaultSellingPricePaise: defaultSellingPricePaise,
  sellingOptions: sellingOptions,
  createdAt: createdAt ?? DateTime.utc(2026, 10, 1, 9),
  updatedAt: updatedAt ?? DateTime.utc(2026, 10, 12, 12),
  version: version,
  isActive: isActive,
  barcode: barcode,
  category: category,
  costBasisBaseQuantity: costBasisBaseQuantity,
  lowStockThresholdBaseQuantity: lowStockThresholdBaseQuantity,
  deactivatedAt: deactivatedAt,
);

CatalogSnapshot snapshot({
  String storeId = 'store-1',
  int revision = 42,
  required List<CatalogProduct> products,
}) => CatalogSnapshot(storeId: storeId, revision: revision, products: products);

void main() {
  late AppDatabase db;
  late SyncCache cache;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    // Forces `beforeOpen`, which enables SQLite foreign-key enforcement.
    await db.customSelect('SELECT 1').get();
    cache = SyncCache(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('applyCatalog', () {
    test('stores every product, option, barcode and version', () async {
      await cache.applyCatalog(
        snapshot(
          products: [
            product(
              id: 'p1',
              name: 'Rice',
              barcode: '890111',
              version: 8,
              sellingOptions: [
                option(
                  id: 'o1',
                  productId: 'p1',
                  label: 'Loose per kg',
                  kind: SellingOptionKind.measured,
                  baseUnitsPerInputUnit: 1000,
                  pricePaise: 6000,
                  pricedBaseQuantity: 1000,
                  sortOrder: 0,
                  version: 3,
                ),
                option(
                  id: 'o2',
                  productId: 'p1',
                  label: 'Retired pack',
                  sortOrder: 1,
                  version: 9,
                  isActive: false,
                  barcode: 'OPT-OLD',
                ),
              ],
            ),
            product(
              id: 'p2',
              name: 'Sugar',
              barcode: '890222',
              version: 4,
              sellingOptions: [
                option(
                  id: 'o3',
                  productId: 'p2',
                  label: 'Per kg',
                  kind: SellingOptionKind.measured,
                  baseUnitsPerInputUnit: 1000,
                  sortOrder: 0,
                  version: 2,
                  barcode: 'OPT-SUG',
                ),
              ],
            ),
          ],
        ),
        'store-1',
      );

      final products = await (db.select(
        db.products,
      )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
      expect(products.map((row) => row.id), ['p1', 'p2']);
      expect(products.first.name, 'Rice');
      expect(products.first.barcode, '890111');
      expect(products.first.baseUnit, 'gram');
      expect(products.first.version, 8);
      expect(products.last.version, 4);

      final rows = await db.select(db.sellingOptions).get();
      expect(rows, hasLength(3));

      // Active and inactive options separate cleanly when read back.
      final active = rows.where((row) => row.isActive).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final inactive = rows.where((row) => !row.isActive).toList();
      expect(active.map((row) => row.id), unorderedEquals(['o1', 'o3']));
      expect(inactive.map((row) => row.id), ['o2']);

      final byId = {for (final row in rows) row.id: row};
      expect(byId['o1']!.kind, 'measured');
      expect(byId['o1']!.version, 3);
      expect(byId['o1']!.baseUnitsPerInputUnit, 1000);
      expect(byId['o2']!.barcode, 'OPT-OLD');
      expect(byId['o3']!.barcode, 'OPT-SUG');
      expect(byId['o3']!.version, 2);
    });

    test(
      'writes the catalogue revision last and leaves stock readiness unset',
      () async {
        expect(await cache.metadata(), isNull);
        expect(SyncCache.isLocallyReady(await cache.metadata()), isFalse);

        await cache.applyCatalog(
          snapshot(
            revision: 42,
            products: [product(id: 'p1', barcode: 'B1')],
          ),
          'store-1',
        );

        final meta = await cache.metadata();
        expect(meta, isNotNull);
        expect(meta!.storeId, 'store-1');
        expect(meta.catalogRevision, 42);
        expect(meta.catalogSyncedAt, isNotNull);
        expect(meta.stockRevision, isNull);
        expect(SyncCache.isCatalogReady(meta), isTrue);
        expect(SyncCache.isLocallyReady(meta), isFalse);

        // A product introduced by the catalogue has temporary stock 0 and is
        // not locally ready until the stock snapshot commits.
        final row = await (db.select(
          db.products,
        )..where((table) => table.id.equals('p1'))).getSingle();
        expect(row.stockBaseQuantity, 0);
      },
    );

    test(
      'preserves cached stock for retained products and zeroes new ones',
      () async {
        final now = DateTime.utc(2026, 1, 1);
        await db
            .into(db.products)
            .insert(
              ProductsCompanion.insert(
                id: 'p1',
                name: 'Old Rice',
                costPricePaise: 1,
                defaultSellingPricePaise: 2,
                baseUnit: 'gram',
                createdAt: now,
                updatedAt: now,
                stockBaseQuantity: const Value(4242),
                version: const Value(3),
              ),
            );

        await cache.applyCatalog(
          snapshot(
            products: [
              product(id: 'p1', name: 'Rice', barcode: 'B1', version: 8),
              product(id: 'p2', name: 'Sugar', version: 1),
            ],
          ),
          'store-1',
        );

        final retained = await (db.select(
          db.products,
        )..where((table) => table.id.equals('p1'))).getSingle();
        expect(retained.stockBaseQuantity, 4242);
        expect(retained.name, 'Rice');
        expect(retained.version, 8);

        final added = await (db.select(
          db.products,
        )..where((table) => table.id.equals('p2'))).getSingle();
        expect(added.stockBaseQuantity, 0);
      },
    );

    test('removes obsolete unreferenced cache rows', () async {
      final now = DateTime.utc(2026, 1, 1);
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: 'gone',
              name: 'Gone',
              costPricePaise: 1,
              defaultSellingPricePaise: 1,
              baseUnit: 'piece',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.sellingOptions)
          .insert(
            SellingOptionsCompanion.insert(
              id: 'gone-opt',
              productId: 'gone',
              label: 'Gone option',
              baseUnitsPerInputUnit: 1,
              pricePaise: 1,
              pricedBaseQuantity: 1,
              sortOrder: 0,
            ),
          );

      await cache.applyCatalog(
        snapshot(
          products: [product(id: 'p1', barcode: 'B1')],
        ),
        'store-1',
      );

      expect(
        await (db.select(
          db.products,
        )..where((table) => table.id.equals('gone'))).getSingleOrNull(),
        isNull,
      );
      expect(
        await (db.select(
          db.sellingOptions,
        )..where((table) => table.id.equals('gone-opt'))).getSingleOrNull(),
        isNull,
      );
    });

    test('a wrong-store snapshot changes nothing', () async {
      await cache.applyCatalog(
        snapshot(
          revision: 5,
          products: [product(id: 'p1', barcode: 'B1')],
        ),
        'store-1',
      );

      await expectLater(
        cache.applyCatalog(
          snapshot(
            storeId: 'store-2',
            revision: 99,
            products: [product(id: 'p9', barcode: 'B9')],
          ),
          'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );

      final products = await db.select(db.products).get();
      expect(products.map((row) => row.id), ['p1']);
      final meta = await cache.metadata();
      expect(meta!.storeId, 'store-1');
      expect(meta.catalogRevision, 5);
    });

    test('a malformed snapshot is rejected without changing any row', () async {
      await cache.applyCatalog(
        snapshot(
          revision: 5,
          products: [
            product(
              id: 'p1',
              name: 'Rice',
              barcode: 'B1',
              sellingOptions: [option(id: 'o1', productId: 'p1')],
            ),
          ],
        ),
        'store-1',
      );

      // Payload parsing itself rejects structurally invalid JSON.
      expect(
        () => CatalogSnapshot.fromJson({
          'store_id': 'store-1',
          'revision': 6,
          'products': [
            {'id': 'p1'},
          ],
        }, expectedStoreId: 'store-1'),
        throwsA(isA<SyncPayloadException>()),
      );

      // An option pointing at a product the snapshot never declares cannot
      // satisfy the child foreign key, so the transaction must roll back.
      final malformed = snapshot(
        revision: 6,
        products: [
          product(
            id: 'p1',
            name: 'Renamed',
            barcode: 'B1',
            sellingOptions: [
              option(id: 'ghost-opt', productId: 'ghost-product'),
            ],
          ),
        ],
      );

      await expectLater(
        cache.applyCatalog(malformed, 'store-1'),
        throwsA(isA<SqliteException>()),
      );

      final p1 = await (db.select(
        db.products,
      )..where((table) => table.id.equals('p1'))).getSingle();
      expect(p1.name, 'Rice');
      expect((await db.select(db.sellingOptions).get()).map((row) => row.id), [
        'o1',
      ]);
      expect((await cache.metadata())!.catalogRevision, 5);
    });

    test(
      'an injected failure after row writes rolls back rows and revision',
      () async {
        final now = DateTime.utc(2026, 1, 1);
        await db
            .into(db.products)
            .insert(
              ProductsCompanion.insert(
                id: 'old',
                name: 'Old',
                barcode: const Value('OLD-1'),
                costPricePaise: 1,
                defaultSellingPricePaise: 1,
                baseUnit: 'piece',
                createdAt: now,
                updatedAt: now,
              ),
            );
        await cache.applyCatalog(
          snapshot(
            revision: 5,
            products: [product(id: 'old', name: 'Old', barcode: 'OLD-1')],
          ),
          'store-1',
        );

        // Two new products share a barcode. The first insert succeeds, then the
        // second violates the unique barcode index mid-transaction.
        await expectLater(
          cache.applyCatalog(
            snapshot(
              revision: 6,
              products: [
                product(id: 'new-1', name: 'New 1', barcode: 'DUP'),
                product(id: 'new-2', name: 'New 2', barcode: 'DUP'),
              ],
            ),
            'store-1',
          ),
          throwsA(isA<SqliteException>()),
        );

        // The old complete snapshot and revision survive; the partially written
        // rows are gone.
        final products = await db.select(db.products).get();
        expect(products.map((row) => row.id), ['old']);
        expect(products.single.name, 'Old');
        expect((await cache.metadata())!.catalogRevision, 5);
      },
    );

    test('retains a referenced absent product as a non-sellable shell and '
        'preserves historical bill lines', () async {
      final now = DateTime.utc(2026, 1, 1);
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              id: 'legacy',
              name: 'Legacy',
              barcode: const Value('LEG'),
              costPricePaise: 1,
              defaultSellingPricePaise: 1,
              baseUnit: 'piece',
              createdAt: now,
              updatedAt: now,
              stockBaseQuantity: const Value(7),
            ),
          );
      await db
          .into(db.sellingOptions)
          .insert(
            SellingOptionsCompanion.insert(
              id: 'legacy-opt',
              productId: 'legacy',
              label: 'Loose',
              baseUnitsPerInputUnit: 1,
              pricePaise: 1,
              pricedBaseQuantity: 1,
              sortOrder: 0,
            ),
          );
      await db
          .into(db.bills)
          .insert(
            BillsCompanion.insert(
              id: 'bill-1',
              number: const Value(1),
              status: 'completed',
              createdAt: now,
              updatedAt: now,
              completedAt: Value(now),
            ),
          );
      await db
          .into(db.billLines)
          .insert(
            BillLinesCompanion.insert(
              id: 'line-1',
              billId: 'bill-1',
              productId: 'legacy',
              productName: 'Legacy',
              sellingOptionId: 'legacy-opt',
              sellingOptionLabel: 'Loose',
              baseUnitsPerInputUnit: 1,
              baseQuantity: 2,
              unitPricePaise: 1,
              pricedBaseQuantity: 1,
              lineTotalPaise: 2,
              createdAt: now,
            ),
          );

      await cache.applyCatalog(
        snapshot(
          products: [product(id: 'fresh', name: 'Fresh', barcode: 'F1')],
        ),
        'store-1',
      );

      // The referenced product survives as a non-sellable shell.
      final shell = await (db.select(
        db.products,
      )..where((table) => table.id.equals('legacy'))).getSingle();
      expect(shell.isActive, isFalse);
      expect(shell.barcode, isNull);
      expect(shell.stockBaseQuantity, 0);
      expect(shell.name, 'Legacy');

      // Its sellable options are gone.
      expect(
        await (db.select(
          db.sellingOptions,
        )..where((table) => table.id.equals('legacy-opt'))).getSingleOrNull(),
        isNull,
      );

      // The historical bill line is untouched.
      final line = await db.select(db.billLines).getSingle();
      expect(line.productId, 'legacy');
      expect(line.productName, 'Legacy');
      expect(line.sellingOptionId, 'legacy-opt');
      expect(line.sellingOptionLabel, 'Loose');
      expect(line.lineTotalPaise, 2);
      expect(await db.select(db.bills).get(), hasLength(1));
    });
  });

  group('clearForStoreChange', () {
    test('clears every store-owned table and resets the singleton', () async {
      final now = DateTime.utc(2026, 1, 1);
      await cache.applyCatalog(
        snapshot(
          revision: 7,
          products: [
            product(
              id: 'p1',
              barcode: 'B1',
              sellingOptions: [option(id: 'o1', productId: 'p1')],
            ),
          ],
        ),
        'store-1',
      );
      await db
          .into(db.stockTransactions)
          .insert(
            StockTransactionsCompanion.insert(
              id: 'tx1',
              productId: 'p1',
              deltaBaseQuantity: 5,
              type: 'opening',
              createdAt: now,
            ),
          );
      await db
          .into(db.bills)
          .insert(
            BillsCompanion.insert(
              id: 'b1',
              number: const Value(1),
              status: 'completed',
              createdAt: now,
              updatedAt: now,
              completedAt: Value(now),
            ),
          );
      await db
          .into(db.billLines)
          .insert(
            BillLinesCompanion.insert(
              id: 'l1',
              billId: 'b1',
              productId: 'p1',
              productName: 'Rice',
              sellingOptionId: 'o1',
              sellingOptionLabel: 'Standard',
              baseUnitsPerInputUnit: 1,
              baseQuantity: 1,
              unitPricePaise: 1,
              pricedBaseQuantity: 1,
              lineTotalPaise: 1,
              createdAt: now,
            ),
          );
      await db
          .into(db.customers)
          .insert(
            CustomersCompanion.insert(
              id: 'c1',
              phoneNumber: '9999999999',
              displayName: 'Asha',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.billSettlements)
          .insert(
            BillSettlementsCompanion.insert(
              id: 's1',
              billId: 'b1',
              method: 'cash',
              status: 'settled',
              amountDuePaise: 1,
              amountTenderedPaise: 1,
              changeDuePaise: 0,
              recordedByUserId: 'u1',
              createdAt: now,
              customerId: const Value('c1'),
            ),
          );
      await db
          .into(db.storePaymentProfiles)
          .insert(
            StorePaymentProfilesCompanion.insert(
              storeId: 'pp1',
              updatedAt: now,
            ),
          );
      await db
          .into(db.productEmbeddings)
          .insert(
            ProductEmbeddingsCompanion.insert(
              imageId: 'img1',
              productId: 'p1',
              modelId: 'model-a',
              dimension: 2,
              vector: Uint8List(8),
            ),
          );

      await cache.clearForStoreChange('store-2');

      expect(await db.select(db.products).get(), isEmpty);
      expect(await db.select(db.sellingOptions).get(), isEmpty);
      expect(await db.select(db.stockTransactions).get(), isEmpty);
      expect(await db.select(db.bills).get(), isEmpty);
      expect(await db.select(db.billLines).get(), isEmpty);
      expect(await db.select(db.customers).get(), isEmpty);
      expect(await db.select(db.billSettlements).get(), isEmpty);
      expect(await db.select(db.storePaymentProfiles).get(), isEmpty);
      expect(await db.select(db.productEmbeddings).get(), isEmpty);

      final meta = await cache.metadata();
      expect(meta, isNotNull);
      expect(meta!.storeId, 'store-2');
      expect(meta.catalogRevision, isNull);
      expect(meta.stockRevision, isNull);
      expect(meta.embeddingRevision, isNull);
      expect(meta.catalogSyncedAt, isNull);
      expect(SyncCache.isLocallyReady(meta), isFalse);
    });
  });
}
