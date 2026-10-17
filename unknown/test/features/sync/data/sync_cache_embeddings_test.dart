import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/sync/data/sync_cache.dart';
import 'package:unknown/features/sync/domain/sync_models.dart';

/// A deterministic little-endian Float32-shaped byte vector of exactly
/// `dimension * 4` bytes. The bytes are opaque to the cache, so a simple
/// rotation is enough to prove they round-trip unchanged.
Uint8List vectorOf(int dimension, {int seed = 0}) => Uint8List.fromList([
  for (var i = 0; i < dimension * 4; i++) (seed + i) % 256,
]);

EmbeddingItem embeddingItem({
  required String imageId,
  required String productId,
  int dimension = 2,
  int seed = 0,
  Uint8List? vectorBytes,
}) => EmbeddingItem(
  imageId: imageId,
  productId: productId,
  vectorBytes: vectorBytes ?? vectorOf(dimension, seed: seed),
);

EmbeddingSnapshot embeddingSnapshot({
  String storeId = 'store-1',
  int revision = 8,
  String modelId = 'model-a',
  int dimension = 2,
  List<EmbeddingItem> items = const [],
}) => EmbeddingSnapshot(
  storeId: storeId,
  revision: revision,
  modelId: modelId,
  dimension: dimension,
  encoding: EmbeddingEncoding.float32LeBase64,
  items: items,
);

CatalogProduct catalogProduct({required String id}) => CatalogProduct(
  id: id,
  name: 'Rice',
  baseUnit: BaseUnit.gram,
  costPricePaise: 120000,
  defaultSellingPricePaise: 140000,
  sellingOptions: const [],
  createdAt: DateTime.utc(2026, 10, 1, 9),
  updatedAt: DateTime.utc(2026, 10, 12, 12),
  version: 8,
  isActive: true,
);

CatalogSnapshot catalogSnapshot({required List<String> productIds}) =>
    CatalogSnapshot(
      storeId: 'store-1',
      revision: 42,
      products: [for (final id in productIds) catalogProduct(id: id)],
    );

Future<List<ProductEmbeddingRow>> readEmbeddings(AppDatabase db) => (db.select(
  db.productEmbeddings,
)..orderBy([(table) => OrderingTerm.asc(table.imageId)])).get();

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

  group('applyEmbeddings', () {
    test('stores raw vectors byte-for-byte, several per product', () async {
      final v1 = vectorOf(2, seed: 0);
      final v2 = vectorOf(2, seed: 10);
      final v3 = vectorOf(2, seed: 200);

      await cache.applyEmbeddings(
        embeddingSnapshot(
          items: [
            embeddingItem(imageId: 'img-1', productId: 'p1', vectorBytes: v1),
            embeddingItem(imageId: 'img-2', productId: 'p1', vectorBytes: v2),
            embeddingItem(imageId: 'img-3', productId: 'p2', vectorBytes: v3),
          ],
        ),
        'store-1',
      );

      final rows = await readEmbeddings(db);
      expect(rows.map((row) => row.imageId), ['img-1', 'img-2', 'img-3']);

      final byId = {for (final row in rows) row.imageId: row};
      // Byte-for-byte: the stored BLOB equals the exact byte list that was
      // handed in; nothing decoded or re-encoded it.
      expect(byId['img-1']!.vector, equals(v1));
      expect(byId['img-2']!.vector, equals(v2));
      expect(byId['img-3']!.vector, equals(v3));
      expect(byId['img-1']!.productId, 'p1');
      expect(byId['img-3']!.productId, 'p2');
      expect(byId['img-1']!.modelId, 'model-a');
      expect(byId['img-1']!.dimension, 2);

      // Multiple image vectors coexist under one product.
      expect(rows.where((row) => row.productId == 'p1'), hasLength(2));
    });

    test('removes absent vectors on a complete replacement', () async {
      await cache.applyEmbeddings(
        embeddingSnapshot(
          revision: 8,
          items: [
            embeddingItem(imageId: 'img-1', productId: 'p1'),
            embeddingItem(imageId: 'img-2', productId: 'p1'),
            embeddingItem(imageId: 'img-3', productId: 'p2'),
          ],
        ),
        'store-1',
      );

      // Same model, new revision: the snapshot is authoritative, so vectors the
      // backend no longer lists disappear rather than lingering.
      await cache.applyEmbeddings(
        embeddingSnapshot(
          revision: 9,
          items: [embeddingItem(imageId: 'img-1', productId: 'p1')],
        ),
        'store-1',
      );

      final rows = await readEmbeddings(db);
      expect(rows.map((row) => row.imageId), ['img-1']);
      expect((await cache.metadata())!.embeddingRevision, 9);
    });

    test(
      'writes embedding metadata and never gates catalogue readiness',
      () async {
        await cache.applyCatalog(
          catalogSnapshot(productIds: ['p1']),
          'store-1',
        );
        expect(await cache.metadata(), isNotNull);

        await cache.applyEmbeddings(
          embeddingSnapshot(
            revision: 8,
            items: [embeddingItem(imageId: 'img-1', productId: 'p1')],
          ),
          'store-1',
        );

        final meta = await cache.metadata();
        expect(meta, isNotNull);
        expect(meta!.storeId, 'store-1');
        expect(meta.embeddingRevision, 8);
        expect(meta.embeddingModelId, 'model-a');
        expect(meta.embeddingDimension, 2);
        expect(meta.embeddingsSyncedAt, isNotNull);
        // Embeddings never touch catalogue/stock readiness.
        expect(meta.catalogRevision, 42);
        expect(meta.stockRevision, isNull);
        expect(SyncCache.isCatalogReady(meta), isTrue);
        expect(SyncCache.isLocallyReady(meta), isFalse);
      },
    );

    test('vectors are queryable by product and by model', () async {
      await cache.applyEmbeddings(
        embeddingSnapshot(
          items: [
            embeddingItem(imageId: 'img-1', productId: 'p1'),
            embeddingItem(imageId: 'img-2', productId: 'p1'),
            embeddingItem(imageId: 'img-3', productId: 'p2'),
          ],
        ),
        'store-1',
      );

      final byProduct = await (db.select(
        db.productEmbeddings,
      )..where((table) => table.productId.equals('p1'))).get();
      expect(
        byProduct.map((row) => row.imageId),
        unorderedEquals(['img-1', 'img-2']),
      );

      final byProductAndModel =
          await (db.select(db.productEmbeddings)..where(
                (table) =>
                    table.productId.equals('p1') &
                    table.modelId.equals('model-a'),
              ))
              .get();
      expect(byProductAndModel, hasLength(2));

      final byUnknownModel = await (db.select(
        db.productEmbeddings,
      )..where((table) => table.modelId.equals('model-b'))).get();
      expect(byUnknownModel, isEmpty);
    });

    test('a new model ID replaces every old vector', () async {
      await cache.applyEmbeddings(
        embeddingSnapshot(
          revision: 8,
          modelId: 'model-a',
          items: [
            embeddingItem(imageId: 'img-1', productId: 'p1'),
            embeddingItem(imageId: 'img-2', productId: 'p2'),
          ],
        ),
        'store-1',
      );

      await cache.applyEmbeddings(
        embeddingSnapshot(
          revision: 8,
          modelId: 'model-b',
          items: [embeddingItem(imageId: 'img-3', productId: 'p1')],
        ),
        'store-1',
      );

      final rows = await readEmbeddings(db);
      expect(rows.map((row) => row.imageId), ['img-3']);
      expect(rows.single.modelId, 'model-b');

      final meta = await cache.metadata();
      expect(meta!.embeddingModelId, 'model-b');
      expect(meta.embeddingRevision, 8);
    });

    test('mixed models never coexist', () async {
      await cache.applyEmbeddings(
        embeddingSnapshot(
          modelId: 'model-a',
          items: [
            embeddingItem(imageId: 'img-1', productId: 'p1'),
            embeddingItem(imageId: 'img-2', productId: 'p1'),
          ],
        ),
        'store-1',
      );
      await cache.applyEmbeddings(
        embeddingSnapshot(
          modelId: 'model-b',
          dimension: 3,
          items: [
            embeddingItem(imageId: 'img-3', productId: 'p1', dimension: 3),
          ],
        ),
        'store-1',
      );

      final rows = await readEmbeddings(db);
      expect(rows.every((row) => row.modelId == 'model-b'), isTrue);
      expect(rows.every((row) => row.dimension == 3), isTrue);
      final staleModel = await (db.select(
        db.productEmbeddings,
      )..where((table) => table.modelId.equals('model-a'))).get();
      expect(staleModel, isEmpty);
      expect((await cache.metadata())!.embeddingDimension, 3);
    });

    test('an invalid vector length rejects the whole snapshot', () async {
      await cache.applyEmbeddings(
        embeddingSnapshot(
          revision: 8,
          items: [embeddingItem(imageId: 'img-keep', productId: 'p1')],
        ),
        'store-1',
      );

      // A single wrong-length vector rejects the complete snapshot: the valid
      // sibling is not written and the previous index/revision survive.
      await expectLater(
        cache.applyEmbeddings(
          embeddingSnapshot(
            revision: 9,
            items: [
              embeddingItem(imageId: 'img-ok', productId: 'p1'),
              EmbeddingItem(
                imageId: 'img-bad',
                productId: 'p1',
                vectorBytes: Uint8List(7),
              ),
            ],
          ),
          'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );

      final rows = await readEmbeddings(db);
      expect(rows.map((row) => row.imageId), ['img-keep']);
      expect((await cache.metadata())!.embeddingRevision, 8);
    });

    test('an invalid vector length on a fresh cache writes nothing', () async {
      await expectLater(
        cache.applyEmbeddings(
          embeddingSnapshot(
            items: [
              EmbeddingItem(
                imageId: 'img-bad',
                productId: 'p1',
                vectorBytes: Uint8List(7),
              ),
            ],
          ),
          'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );

      expect(await readEmbeddings(db), isEmpty);
      expect(await cache.metadata(), isNull);
    });

    test('a wrong-store snapshot changes nothing', () async {
      await cache.applyEmbeddings(
        embeddingSnapshot(
          revision: 8,
          items: [embeddingItem(imageId: 'img-1', productId: 'p1')],
        ),
        'store-1',
      );

      // Snapshot store id disagrees with the selected store.
      await expectLater(
        cache.applyEmbeddings(
          embeddingSnapshot(
            storeId: 'store-2',
            revision: 9,
            items: [embeddingItem(imageId: 'img-2', productId: 'p1')],
          ),
          'store-1',
        ),
        throwsA(isA<SyncPayloadException>()),
      );

      // Snapshot matches the requested store but the cached stamp is another
      // store, so the write is still refused.
      await expectLater(
        cache.applyEmbeddings(
          embeddingSnapshot(
            storeId: 'store-2',
            revision: 10,
            items: [embeddingItem(imageId: 'img-2', productId: 'p1')],
          ),
          'store-2',
        ),
        throwsA(isA<SyncPayloadException>()),
      );

      final rows = await readEmbeddings(db);
      expect(rows.map((row) => row.imageId), ['img-1']);
      final meta = await cache.metadata();
      expect(meta!.storeId, 'store-1');
      expect(meta.embeddingRevision, 8);
    });

    test(
      'an injected failure after row writes preserves the previous index',
      () async {
        await cache.applyEmbeddings(
          embeddingSnapshot(
            revision: 8,
            items: [
              embeddingItem(imageId: 'img-1', productId: 'p1'),
              embeddingItem(imageId: 'img-2', productId: 'p2'),
            ],
          ),
          'store-1',
        );

        // The metadata write is the last step; making it throw after the vector
        // rewrite proves the whole replacement rolls back.
        final failing = SyncCache(
          db,
          now: () => throw StateError('injected failure'),
        );

        await expectLater(
          failing.applyEmbeddings(
            embeddingSnapshot(
              revision: 20,
              items: [embeddingItem(imageId: 'img-9', productId: 'p1')],
            ),
            'store-1',
          ),
          throwsA(isA<StateError>()),
        );

        final rows = await readEmbeddings(db);
        expect(rows.map((row) => row.imageId), ['img-1', 'img-2']);
        final meta = await cache.metadata();
        expect(meta!.embeddingRevision, 8);
        expect(meta.embeddingModelId, 'model-a');
        expect(meta.embeddingDimension, 2);
      },
    );

    test('a duplicate row failure rolls back the whole replacement', () async {
      await cache.applyEmbeddings(
        embeddingSnapshot(
          revision: 8,
          items: [embeddingItem(imageId: 'img-keep', productId: 'p1')],
        ),
        'store-1',
      );

      // Two items share a primary key: the first insert succeeds, then the
      // second violates the primary key mid-transaction.
      await expectLater(
        cache.applyEmbeddings(
          embeddingSnapshot(
            revision: 9,
            items: [
              embeddingItem(imageId: 'img-dup', productId: 'p1'),
              embeddingItem(imageId: 'img-dup', productId: 'p2'),
            ],
          ),
          'store-1',
        ),
        throwsA(isA<SqliteException>()),
      );

      final rows = await readEmbeddings(db);
      expect(rows.map((row) => row.imageId), ['img-keep']);
      expect((await cache.metadata())!.embeddingRevision, 8);
    });
  });
}
