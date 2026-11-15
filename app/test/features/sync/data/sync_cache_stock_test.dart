import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/sync/data/sync_cache.dart';
import 'package:maneeo/features/sync/domain/sync_models.dart';

CatalogProduct catalogProduct({required String id, int version = 8}) =>
    CatalogProduct(
      id: id,
      name: 'Rice',
      baseUnit: BaseUnit.gram,
      costPricePaise: 120000,
      defaultSellingPricePaise: 140000,
      sellingOptions: const [],
      createdAt: DateTime.utc(2026, 10, 1, 9),
      updatedAt: DateTime.utc(2026, 10, 12, 12),
      version: version,
      isActive: true,
      barcode: 'B-$id',
    );

CatalogSnapshot catalogSnapshot({
  String storeId = 'store-1',
  int revision = 42,
  required List<CatalogProduct> products,
}) => CatalogSnapshot(storeId: storeId, revision: revision, products: products);

StockItem stockItem({
  required String productId,
  required int stockBaseQuantity,
  required int productVersion,
  int committedBaseQuantity = 0,
  DateTime? updatedAt,
}) => StockItem(
  productId: productId,
  stockBaseQuantity: stockBaseQuantity,
  committedBaseQuantity: committedBaseQuantity,
  productVersion: productVersion,
  updatedAt: updatedAt ?? DateTime.utc(2026, 10, 13, 12),
);

StockSnapshot stockSnapshot({
  String storeId = 'store-1',
  int revision = 194,
  required List<StockItem> items,
}) => StockSnapshot(storeId: storeId, revision: revision, items: items);

Future<ProductRow> readProduct(AppDatabase db, String id) =>
    (db.select(db.products)..where((table) => table.id.equals(id))).getSingle();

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

  group('applyStock', () {
    test('updates stock and product version together', () async {
      await cache.applyCatalog(
        catalogSnapshot(
          products: [
            catalogProduct(id: 'p1', version: 8),
            catalogProduct(id: 'p2', version: 4),
          ],
        ),
        'store-1',
      );

      await cache.applyStock(
        stockSnapshot(
          revision: 194,
          items: [
            stockItem(
              productId: 'p1',
              stockBaseQuantity: 17500,
              productVersion: 9,
            ),
            stockItem(productId: 'p2', stockBaseQuantity: 3, productVersion: 4),
          ],
        ),
        'store-1',
      );

      final p1 = await readProduct(db, 'p1');
      expect(p1.stockBaseQuantity, 17500);
      expect(p1.version, 9);
      final p2 = await readProduct(db, 'p2');
      expect(p2.stockBaseQuantity, 3);
      expect(p2.version, 4);
    });

    test('writes the committed quantity next to the stock', () async {
      await cache.applyCatalog(
        catalogSnapshot(products: [catalogProduct(id: 'p1')]),
        'store-1',
      );
      await cache.applyStock(
        stockSnapshot(
          items: [
            stockItem(
              productId: 'p1',
              stockBaseQuantity: 1000,
              committedBaseQuantity: 800,
              productVersion: 2,
            ),
          ],
        ),
        'store-1',
      );

      expect((await readProduct(db, 'p1')).committedBaseQuantity, 800);
    });

    test('commits stockRevision last and flips local readiness', () async {
      await cache.applyCatalog(
        catalogSnapshot(products: [catalogProduct(id: 'p1')]),
        'store-1',
      );

      // Catalogue alone leaves stock unready.
      final afterCatalog = await cache.metadata();
      expect(afterCatalog!.stockRevision, isNull);
      expect(afterCatalog.stockSyncedAt, isNull);
      expect(SyncCache.isLocallyReady(afterCatalog), isFalse);

      await cache.applyStock(
        stockSnapshot(
          revision: 194,
          items: [
            stockItem(
              productId: 'p1',
              stockBaseQuantity: 17500,
              productVersion: 9,
            ),
          ],
        ),
        'store-1',
      );

      final meta = await cache.metadata();
      expect(meta!.catalogRevision, 42);
      expect(meta.stockRevision, 194);
      expect(meta.stockSyncedAt, isNotNull);
      expect(SyncCache.isLocallyReady(meta), isTrue);
    });

    test('a missing product ID rejects the whole snapshot', () async {
      await cache.applyCatalog(
        catalogSnapshot(products: [catalogProduct(id: 'p1', version: 8)]),
        'store-1',
      );

      await expectLater(
        cache.applyStock(
          stockSnapshot(
            revision: 194,
            items: [
              stockItem(
                productId: 'p1',
                stockBaseQuantity: 500,
                productVersion: 9,
              ),
              stockItem(
                productId: 'ghost',
                stockBaseQuantity: 1,
                productVersion: 2,
              ),
            ],
          ),
          'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );

      // No partial application: even the valid product is untouched and no
      // stock revision committed.
      final p1 = await readProduct(db, 'p1');
      expect(p1.stockBaseQuantity, 0);
      expect(p1.version, 8);
      final meta = await cache.metadata();
      expect(meta!.stockRevision, isNull);
      expect(meta.stockSyncedAt, isNull);
    });

    test('a wrong-store snapshot changes nothing', () async {
      await cache.applyCatalog(
        catalogSnapshot(products: [catalogProduct(id: 'p1', version: 8)]),
        'store-1',
      );

      // Snapshot store id disagrees with the selected store.
      await expectLater(
        cache.applyStock(
          stockSnapshot(
            storeId: 'store-2',
            revision: 194,
            items: [
              stockItem(
                productId: 'p1',
                stockBaseQuantity: 500,
                productVersion: 9,
              ),
            ],
          ),
          'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );

      // Snapshot matches the requested store but the cached store stamp is a
      // different store, so the write is still refused.
      await expectLater(
        cache.applyStock(
          stockSnapshot(
            storeId: 'store-2',
            revision: 195,
            items: [
              stockItem(
                productId: 'p1',
                stockBaseQuantity: 500,
                productVersion: 9,
              ),
            ],
          ),
          'store-2',
        ),
        throwsA(isA<SyncPayloadException>()),
      );

      final p1 = await readProduct(db, 'p1');
      expect(p1.stockBaseQuantity, 0);
      expect(p1.version, 8);
      final meta = await cache.metadata();
      expect(meta!.storeId, 'store-1');
      expect(meta.stockRevision, isNull);
    });

    test(
      'an injected failure rolls back quantities, versions and revision',
      () async {
        await cache.applyCatalog(
          catalogSnapshot(products: [catalogProduct(id: 'p1', version: 8)]),
          'store-1',
        );
        await cache.applyStock(
          stockSnapshot(
            revision: 10,
            items: [
              stockItem(
                productId: 'p1',
                stockBaseQuantity: 100,
                productVersion: 9,
              ),
            ],
          ),
          'store-1',
        );

        // The revision write is the last step; making it throw after the row
        // updates proves the whole stock application rolls back.
        final failing = SyncCache(
          db,
          now: () => throw StateError('injected failure'),
        );

        await expectLater(
          failing.applyStock(
            stockSnapshot(
              revision: 20,
              items: [
                stockItem(
                  productId: 'p1',
                  stockBaseQuantity: 500,
                  productVersion: 11,
                ),
              ],
            ),
            'store-1',
          ),
          throwsA(isA<StateError>()),
        );

        final p1 = await readProduct(db, 'p1');
        expect(p1.stockBaseQuantity, 100);
        expect(p1.version, 9);
        final meta = await cache.metadata();
        expect(meta!.stockRevision, 10);
        expect(SyncCache.isLocallyReady(meta), isTrue);
      },
    );

    test('stock cannot apply before the catalogue contains all IDs', () async {
      // No catalogue applied yet: there is nothing to attach stock to.
      await expectLater(
        cache.applyStock(
          stockSnapshot(
            revision: 194,
            items: [
              stockItem(
                productId: 'p1',
                stockBaseQuantity: 17500,
                productVersion: 9,
              ),
            ],
          ),
          'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );
      expect(await cache.metadata(), isNull);

      // Once the catalogue commits, the same stock snapshot applies.
      await cache.applyCatalog(
        catalogSnapshot(products: [catalogProduct(id: 'p1', version: 8)]),
        'store-1',
      );
      await cache.applyStock(
        stockSnapshot(
          revision: 194,
          items: [
            stockItem(
              productId: 'p1',
              stockBaseQuantity: 17500,
              productVersion: 9,
            ),
          ],
        ),
        'store-1',
      );

      final p1 = await readProduct(db, 'p1');
      expect(p1.stockBaseQuantity, 17500);
      expect((await cache.metadata())!.stockRevision, 194);
    });

    test(
      'a lower response product version cannot reduce the local version',
      () async {
        await cache.applyCatalog(
          catalogSnapshot(products: [catalogProduct(id: 'p1', version: 12)]),
          'store-1',
        );

        await cache.applyStock(
          stockSnapshot(
            revision: 194,
            items: [
              stockItem(
                productId: 'p1',
                stockBaseQuantity: 7,
                productVersion: 5,
              ),
            ],
          ),
          'store-1',
        );

        final p1 = await readProduct(db, 'p1');
        expect(p1.version, 12);
        expect(p1.stockBaseQuantity, 7);
      },
    );
  });
}
