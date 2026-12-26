import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/sync/application/sync_controller.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';
import 'package:maneeo/features/sync/data/sync_cache.dart';
import 'package:maneeo/features/sync/data/sync_repository.dart';
import 'package:maneeo/features/sync/domain/sync_models.dart';

// --- Domain fixtures --------------------------------------------------------

SyncEmbeddingModel model({String id = 'm1', int dimension = 2}) =>
    SyncEmbeddingModel(
      id: id,
      dimension: dimension,
      encoding: EmbeddingEncoding.float32LeBase64,
    );

SyncManifest manifest({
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
  embeddingModel: model(id: modelId, dimension: dimension),
  generatedAt: DateTime.utc(2026, 1, 1),
);

CatalogProduct catalogProduct({
  String id = 'p1',
  String name = 'Rice',
  int version = 1,
  bool isActive = true,
  String? barcode,
}) => CatalogProduct(
  id: id,
  name: name,
  baseUnit: BaseUnit.piece,
  costPricePaise: 100,
  defaultSellingPricePaise: 200,
  sellingOptions: const [],
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
  version: version,
  isActive: isActive,
  barcode: barcode,
);

CatalogSnapshot catalogSnapshot({
  String storeId = 'store-1',
  int revision = 1,
  List<CatalogProduct>? products,
}) => CatalogSnapshot(
  storeId: storeId,
  revision: revision,
  products: products ?? [catalogProduct()],
);

StockItem stockItem({
  String productId = 'p1',
  int quantity = 5,
  int version = 1,
}) => StockItem(
  productId: productId,
  stockBaseQuantity: quantity,
  productVersion: version,
  updatedAt: DateTime.utc(2026, 1, 1),
);

StockSnapshot stockSnapshot({
  String storeId = 'store-1',
  int revision = 1,
  List<StockItem>? items,
}) => StockSnapshot(
  storeId: storeId,
  revision: revision,
  items: items ?? [stockItem()],
);

EmbeddingItem embeddingItem({
  String imageId = 'i1',
  String productId = 'p1',
  int dimension = 2,
}) => EmbeddingItem(
  imageId: imageId,
  productId: productId,
  vectorBytes: Uint8List(dimension * 4),
);

EmbeddingSnapshot embeddingSnapshot({
  String storeId = 'store-1',
  int revision = 1,
  String modelId = 'm1',
  int dimension = 2,
  List<EmbeddingItem>? items,
}) => EmbeddingSnapshot(
  storeId: storeId,
  revision: revision,
  modelId: modelId,
  dimension: dimension,
  encoding: EmbeddingEncoding.float32LeBase64,
  items: items ?? [embeddingItem(dimension: dimension)],
);

// --- Test doubles -----------------------------------------------------------

class _FakeSessionController extends SessionController {
  int epoch = 0;

  @override
  int get sessionEpoch => epoch;

  @override
  SessionState build() => const SessionSignedOut();
}

class _Repo implements SyncRepository {
  SyncManifest? manifest;
  Object? manifestError;
  Object? catalogError;
  Object? Function(int call)? catalogErrorForCall;
  Object? stockError;
  Object? embeddingsError;

  CatalogSnapshot Function(int call)? catalog;
  StockSnapshot Function(int call)? stock;
  EmbeddingSnapshot Function(int call)? embeddings;

  Completer<void>? manifestGate;
  Completer<void>? catalogGate;
  Completer<void>? stockGate;
  Completer<void>? embeddingsGate;

  Completer<void>? manifestRequested;
  Completer<void>? catalogRequested;
  Completer<void>? stockRequested;
  Completer<void>? embeddingsRequested;

  int manifestCalls = 0;
  int catalogCalls = 0;
  int stockCalls = 0;
  int embeddingsCalls = 0;
  final List<String> order = [];

  @override
  Future<SyncManifest> getManifest({required String expectedStoreId}) async {
    manifestCalls++;
    order.add('manifest');
    manifestRequested?.complete();
    if (manifestGate != null) await manifestGate!.future;
    if (manifestError != null) throw manifestError!;
    return manifest!;
  }

  @override
  Future<CatalogSnapshot> getCatalog({required String expectedStoreId}) async {
    final call = ++catalogCalls;
    order.add('catalog');
    catalogRequested?.complete();
    if (catalogGate != null) await catalogGate!.future;
    final error = catalogErrorForCall?.call(call) ?? catalogError;
    if (error != null) throw error;
    return catalog!(call);
  }

  @override
  Future<StockSnapshot> getStock({required String expectedStoreId}) async {
    final call = ++stockCalls;
    order.add('stock');
    stockRequested?.complete();
    if (stockGate != null) await stockGate!.future;
    if (stockError != null) throw stockError!;
    return stock!(call);
  }

  @override
  Future<EmbeddingSnapshot> getEmbeddings({
    required String expectedStoreId,
    int? expectedDimension,
  }) async {
    final call = ++embeddingsCalls;
    order.add('embeddings');
    embeddingsRequested?.complete();
    if (embeddingsGate != null) await embeddingsGate!.future;
    if (embeddingsError != null) throw embeddingsError!;
    return embeddings!(call);
  }
}

class _FailOnceClearSyncCache extends SyncCache {
  _FailOnceClearSyncCache(super.database);

  int clearCalls = 0;

  @override
  Future<void> clearForStoreChange(String newStoreId) async {
    clearCalls++;
    if (clearCalls == 1) {
      throw StateError('simulated cache clear failure');
    }
    await super.clearForStoreChange(newStoreId);
  }
}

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

  ProviderContainer createContainer(
    _Repo repo, {
    _FakeSessionController? session,
    String? storeId = 'store-1',
    DateTime Function()? now,
    Duration staleInterval = const Duration(minutes: 5),
    SyncCache? cacheOverride,
  }) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncRepositoryProvider.overrideWithValue(repo),
        if (cacheOverride != null)
          syncCacheProvider.overrideWithValue(cacheOverride),
        sessionControllerProvider.overrideWith(
          () => session ?? _FakeSessionController(),
        ),
        syncResumeStaleIntervalProvider.overrideWithValue(staleInterval),
        if (now != null) syncNowProvider.overrideWithValue(now),
      ],
    );
    if (storeId != null) {
      container.read(selectedStoreIdProvider.notifier).setStoreId(storeId);
    }
    return container;
  }

  SyncState stateOf(ProviderContainer container) =>
      container.read(syncControllerProvider);

  group('manifest comparison', () {
    test('a matching manifest issues one request and no snapshots', () async {
      await cache.applyCatalog(
        catalogSnapshot(revision: 7, products: [catalogProduct()]),
        'store-1',
      );
      await cache.applyStock(stockSnapshot(revision: 9), 'store-1');
      await cache.applyEmbeddings(embeddingSnapshot(revision: 3), 'store-1');

      final repo = _Repo()
        ..manifest = manifest(catalog: 7, stock: 9, embedding: 3);
      final container = createContainer(repo);
      addTearDown(container.dispose);

      await container
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.startup);

      expect(repo.manifestCalls, 1);
      expect(repo.catalogCalls, 0);
      expect(repo.stockCalls, 0);
      expect(repo.embeddingsCalls, 0);
      final metadata = await cache.metadata();
      expect(metadata!.catalogRevision, 7);
      expect(metadata.stockRevision, 9);
      expect(metadata.embeddingRevision, 3);
    });

    test('a changed catalogue commits before the dependent stock', () async {
      final repo = _Repo()
        ..manifest = manifest(catalog: 2, stock: 2, embedding: 2)
        ..catalog = ((_) => catalogSnapshot(revision: 2))
        ..stock = ((_) => stockSnapshot(revision: 2))
        ..embeddings = ((_) => embeddingSnapshot(revision: 2));
      final container = createContainer(repo);
      addTearDown(container.dispose);

      await container
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.startup);

      expect(
        repo.order.indexOf('catalog'),
        lessThan(repo.order.indexOf('stock')),
      );
      expect(repo.catalogCalls, 1);
      expect(repo.stockCalls, 1);
    });

    test(
      'commits snapshot revisions rather than the manifest values',
      () async {
        final repo = _Repo()
          ..manifest = manifest(catalog: 2, stock: 2, embedding: 2)
          ..catalog = ((_) => catalogSnapshot(revision: 5))
          ..stock = ((_) => stockSnapshot(revision: 9))
          ..embeddings = ((_) => embeddingSnapshot(revision: 4));
        final container = createContainer(repo);
        addTearDown(container.dispose);

        await container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);

        final metadata = await cache.metadata();
        expect(metadata!.catalogRevision, 5);
        expect(metadata.stockRevision, 9);
        expect(metadata.embeddingRevision, 4);
        // The dataset state reports the committed revisions as successes.
        expect(stateOf(container).catalog.isSynced, isTrue);
        expect(stateOf(container).stock.isSynced, isTrue);
        expect(stateOf(container).embeddings.isSynced, isTrue);
      },
    );

    test('refreshes embeddings independently when only they changed', () async {
      await cache.applyCatalog(catalogSnapshot(revision: 1), 'store-1');
      await cache.applyStock(stockSnapshot(revision: 1), 'store-1');
      await cache.applyEmbeddings(
        embeddingSnapshot(revision: 1, modelId: 'old-model'),
        'store-1',
      );

      final repo = _Repo()
        ..manifest = manifest(catalog: 1, stock: 1, embedding: 1, modelId: 'm1')
        ..embeddings = ((_) => embeddingSnapshot(revision: 1, modelId: 'm1'));
      final container = createContainer(repo);
      addTearDown(container.dispose);

      await container
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.startup);

      expect(repo.catalogCalls, 0);
      expect(repo.stockCalls, 0);
      expect(repo.embeddingsCalls, 1);
      final metadata = await cache.metadata();
      expect(metadata!.embeddingModelId, 'm1');
    });
  });

  group('readiness and availability', () {
    test(
      'cached Billing readiness is visible while the manifest is in flight',
      () async {
        await cache.applyCatalog(catalogSnapshot(revision: 1), 'store-1');
        await cache.applyStock(stockSnapshot(revision: 1), 'store-1');

        final repo = _Repo()
          ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
          ..manifestGate = Completer<void>()
          ..manifestRequested = Completer<void>();
        final container = createContainer(repo);
        addTearDown(container.dispose);

        final refresh = container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);
        await repo.manifestRequested!.future;

        expect(stateOf(container).isRefreshing, isTrue);
        expect(stateOf(container).isBillingReady, isTrue);
        expect(SyncCache.isLocallyReady(await cache.metadata()), isTrue);

        repo.manifestGate!.complete();
        await refresh;
      },
    );

    test(
      'first install becomes locally ready only after catalogue and stock',
      () async {
        final repo = _Repo()
          ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
          ..catalog = ((_) => catalogSnapshot(revision: 1))
          ..stock = ((_) => stockSnapshot(revision: 1))
          ..embeddings = ((_) => embeddingSnapshot(revision: 1))
          ..stockGate = Completer<void>()
          ..stockRequested = Completer<void>();
        final container = createContainer(repo);
        addTearDown(container.dispose);

        final refresh = container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);
        await repo.stockRequested!.future;

        // Catalogue committed, stock still pending: not locally ready yet.
        final midway = await cache.metadata();
        expect(midway!.catalogRevision, 1);
        expect(midway.stockRevision, isNull);
        expect(stateOf(container).isBillingReady, isFalse);

        repo.stockGate!.complete();
        await refresh;

        expect(stateOf(container).isBillingReady, isTrue);
        expect(SyncCache.isLocallyReady(await cache.metadata()), isTrue);
      },
    );

    test('embeddings never gate Billing readiness', () async {
      final repo = _Repo()
        ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
        ..catalog = ((_) => catalogSnapshot(revision: 1))
        ..stock = ((_) => stockSnapshot(revision: 1))
        ..embeddingsError = const NetworkUnavailableException();
      final container = createContainer(repo);
      addTearDown(container.dispose);

      await container
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.startup);

      expect(stateOf(container).isBillingReady, isTrue);
      expect(stateOf(container).embeddings.hasError, isTrue);
      expect(stateOf(container).catalog.isSynced, isTrue);
      expect(stateOf(container).stock.isSynced, isTrue);
    });
  });

  group('coalescing and lifecycle', () {
    test(
      'simultaneous startup and billingEntry share one in-flight refresh',
      () async {
        final repo = _Repo()
          ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
          ..manifestGate = Completer<void>()
          ..manifestRequested = Completer<void>();
        final container = createContainer(repo);
        addTearDown(container.dispose);

        final controller = container.read(syncControllerProvider.notifier);
        final first = controller.checkAndRefresh(reason: SyncReason.startup);
        final second = controller.checkAndRefresh(
          reason: SyncReason.billingEntry,
        );

        expect(identical(first, second), isTrue);
        await repo.manifestRequested!.future;
        await Future<void>.delayed(Duration.zero);
        expect(repo.manifestCalls, 1);

        repo.manifestGate!.complete();
        await Future.wait([first, second]);
        expect(repo.manifestCalls, 1);
      },
    );

    test('repeated resume inside the stale interval does nothing', () async {
      var now = DateTime.utc(2026, 1, 1, 10);
      final repo = _Repo()
        ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
        ..catalog = ((_) => catalogSnapshot(revision: 1))
        ..stock = ((_) => stockSnapshot(revision: 1))
        ..embeddings = ((_) => embeddingSnapshot(revision: 1));
      final container = createContainer(
        repo,
        now: () => now,
        staleInterval: const Duration(minutes: 5),
      );
      addTearDown(container.dispose);

      final controller = container.read(syncControllerProvider.notifier);
      await controller.checkAndRefresh(reason: SyncReason.appResume);
      expect(repo.manifestCalls, 1);

      now = now.add(const Duration(minutes: 1));
      await controller.checkAndRefresh(reason: SyncReason.appResume);
      expect(repo.manifestCalls, 1, reason: 'inside the stale interval');

      now = now.add(const Duration(minutes: 5));
      await controller.checkAndRefresh(reason: SyncReason.appResume);
      expect(repo.manifestCalls, 2, reason: 'past the stale interval');
    });

    test(
      'a follow-up check after a draft sync skips a fresh manifest',
      () async {
        var now = DateTime.utc(2026, 1, 1, 10);
        final repo = _Repo()
          ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
          ..catalog = ((_) => catalogSnapshot(revision: 1))
          ..stock = ((_) => stockSnapshot(revision: 1))
          ..embeddings = ((_) => embeddingSnapshot(revision: 1));
        final container = createContainer(
          repo,
          now: () => now,
          staleInterval: const Duration(minutes: 5),
        );
        addTearDown(container.dispose);

        final controller = container.read(syncControllerProvider.notifier);
        await controller.checkAndRefresh(reason: SyncReason.billingEntry);
        expect(repo.manifestCalls, 1);

        now = now.add(const Duration(seconds: 10));
        await controller.checkAndRefresh(reason: SyncReason.followUp);
        expect(repo.manifestCalls, 1, reason: 'checked moments ago');

        now = now.add(const Duration(minutes: 5));
        await controller.checkAndRefresh(reason: SyncReason.followUp);
        expect(repo.manifestCalls, 2, reason: 'past the stale interval');
      },
    );

    test('no selected store performs no request', () async {
      final repo = _Repo()..manifest = manifest();
      final container = createContainer(repo, storeId: null);
      addTearDown(container.dispose);

      await container
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.startup);
      expect(repo.manifestCalls, 0);
    });
  });

  group('coalescing follow-ups', () {
    test(
      'a newer invalidation during refresh gets one follow-up check',
      () async {
        await cache.applyCatalog(catalogSnapshot(revision: 1), 'store-1');
        await cache.applyStock(stockSnapshot(revision: 1), 'store-1');
        final repo = _Repo()
          ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
          ..manifestGate = Completer<void>()
          ..manifestRequested = Completer<void>();
        final container = createContainer(repo);
        addTearDown(container.dispose);

        final controller = container.read(syncControllerProvider.notifier);
        final first = controller.invalidate({SyncDataset.catalog});
        await repo.manifestRequested!.future;

        final gate = repo.manifestGate!;
        repo
          ..manifestGate = null
          ..manifestRequested = null;
        final second = controller.invalidate({SyncDataset.catalog});
        gate.complete();
        await Future.wait([first, second]);

        for (
          var attempt = 0;
          attempt < 10 && repo.manifestCalls < 2;
          attempt++
        ) {
          await Future<void>.delayed(Duration.zero);
        }

        expect(repo.manifestCalls, 2);
        expect(stateOf(container).staleDatasets, isEmpty);
      },
    );
  });

  group('stale session safety', () {
    test(
      'a completion from an old store cannot write into the new cache',
      () async {
        final session = _FakeSessionController();
        final repo = _Repo()
          ..manifest = manifest(
            storeId: 'store-1',
            catalog: 1,
            stock: 1,
            embedding: 1,
          )
          ..catalogGate = Completer<void>()
          ..catalogRequested = Completer<void>()
          ..catalog = ((_) => catalogSnapshot(storeId: 'store-1', revision: 1));
        final container = createContainer(repo, session: session);
        addTearDown(container.dispose);

        final refresh = container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);
        await repo.catalogRequested!.future;

        // Switch store: reset the session epoch, clear for the new store, and
        // move the selected store id before the old response resolves.
        session.epoch = 1;
        await cache.clearForStoreChange('store-2');
        container.read(selectedStoreIdProvider.notifier).setStoreId('store-2');

        repo.catalogGate!.complete();
        await refresh;

        final metadata = await cache.metadata();
        expect(metadata!.storeId, 'store-2');
        expect(metadata.catalogRevision, isNull);
        final products = await db.select(db.products).get();
        expect(products, isEmpty);
        expect(stateOf(container).catalog.activity, SyncActivity.idle);
      },
    );
  });

  group('failure policy', () {
    test(
      'manifest failure with cache keeps Billing usable and marks stale',
      () async {
        await cache.applyCatalog(catalogSnapshot(revision: 1), 'store-1');
        await cache.applyStock(stockSnapshot(revision: 1), 'store-1');

        final repo = _Repo()
          ..manifestError = const NetworkUnavailableException()
          ..catalog = ((_) => catalogSnapshot(revision: 1))
          ..stock = ((_) => stockSnapshot(revision: 1))
          ..embeddings = ((_) => embeddingSnapshot(revision: 1));
        final container = createContainer(repo);
        addTearDown(container.dispose);

        await container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);

        expect(stateOf(container).isStale, isTrue);
        expect(stateOf(container).requiresRetry, isFalse);
        expect(stateOf(container).isBillingReady, isTrue);
        expect(stateOf(container).isRefreshing, isFalse);
        // No snapshots were attempted and the cache is intact.
        expect(repo.catalogCalls, 0);
        expect(SyncCache.isLocallyReady(await cache.metadata()), isTrue);
      },
    );

    test(
      'first-run manifest failure exposes retry instead of an empty store',
      () async {
        final repo = _Repo()
          ..manifestError = const NetworkUnavailableException();
        final container = createContainer(repo);
        addTearDown(container.dispose);

        await container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);

        expect(stateOf(container).requiresRetry, isTrue);
        expect(stateOf(container).isStale, isFalse);
        expect(stateOf(container).isBillingReady, isFalse);
        expect(stateOf(container).lastErrorMessage, isNotNull);
      },
    );

    test(
      'catalogue failure prevents the dependent stock application',
      () async {
        final repo = _Repo()
          ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
          ..catalogError = const NetworkUnavailableException()
          ..stock = ((_) => stockSnapshot(revision: 1))
          ..embeddings = ((_) => embeddingSnapshot(revision: 1));
        final container = createContainer(repo);
        addTearDown(container.dispose);

        await container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);

        expect(repo.catalogCalls, 1);
        expect(repo.stockCalls, 0);
        expect(stateOf(container).catalog.hasError, isTrue);
        expect(stateOf(container).stock.hasError, isFalse);
      },
    );

    test('permission denial stops the refresh without writing', () async {
      final repo = _Repo()..manifestError = const PermissionDeniedException();
      final container = createContainer(repo);
      addTearDown(container.dispose);

      await container
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.startup);

      expect(repo.catalogCalls, 0);
      expect(repo.stockCalls, 0);
      expect(repo.embeddingsCalls, 0);
      expect(await db.select(db.products).get(), isEmpty);
      // The ApiClient's existing onPermissionDenied re-bootstrap is unchanged;
      // the coordinator simply stops and surfaces the failure.
      expect(stateOf(container).lastErrorMessage, isNotNull);
    });
  });

  group('failure recovery', () {
    test(
      'first stock snapshot failure keeps Billing blocked for retry',
      () async {
        final repo = _Repo()
          ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
          ..catalog = ((_) => catalogSnapshot(revision: 1))
          ..stockError = const NetworkUnavailableException()
          ..embeddings = ((_) => embeddingSnapshot(revision: 1));
        final container = createContainer(repo);
        addTearDown(container.dispose);

        await container
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.startup);

        expect(stateOf(container).isBillingReady, isFalse);
        expect(stateOf(container).requiresRetry, isTrue);
        expect(stateOf(container).isStale, isFalse);
        expect(SyncCache.isLocallyReady(await cache.metadata()), isFalse);
      },
    );

    test('failed snapshot does not schedule an automatic retry loop', () async {
      await cache.applyCatalog(catalogSnapshot(revision: 1), 'store-1');
      await cache.applyStock(stockSnapshot(revision: 1), 'store-1');

      final repo = _Repo()
        ..manifest = manifest(catalog: 2, stock: 1, embedding: 1)
        ..catalogErrorForCall = ((call) =>
            call == 1 ? const NetworkUnavailableException() : null)
        ..catalog = ((_) => catalogSnapshot(revision: 2))
        ..embeddings = ((_) => embeddingSnapshot(revision: 1));
      final container = createContainer(repo);
      addTearDown(container.dispose);

      await container.read(syncControllerProvider.notifier).invalidate({
        SyncDataset.catalog,
      });
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(repo.catalogCalls, 1);
      expect(stateOf(container).staleDatasets, contains(SyncDataset.catalog));
    });

    test(
      'cache store mismatch clear failure blocks refresh and retry recovers',
      () async {
        await cache.applyCatalog(
          catalogSnapshot(storeId: 'store-old', revision: 1),
          'store-old',
        );
        await cache.applyStock(
          stockSnapshot(storeId: 'store-old', revision: 1),
          'store-old',
        );
        final failingCache = _FailOnceClearSyncCache(db);
        final repo = _Repo()
          ..manifest = manifest(catalog: 1, stock: 1, embedding: 1)
          ..catalog = ((_) => catalogSnapshot(revision: 1))
          ..stock = ((_) => stockSnapshot(revision: 1))
          ..embeddings = ((_) => embeddingSnapshot(revision: 1));
        final container = createContainer(repo, cacheOverride: failingCache);
        addTearDown(container.dispose);

        final controller = container.read(syncControllerProvider.notifier);
        await controller.checkAndRefresh(reason: SyncReason.startup);

        expect(failingCache.clearCalls, 1);
        expect(repo.manifestCalls, 0);
        expect(stateOf(container).requiresRetry, isTrue);
        expect(stateOf(container).isBillingReady, isFalse);
        expect((await failingCache.metadata())!.storeId, 'store-old');

        await controller.checkAndRefresh(reason: SyncReason.startup);

        expect(failingCache.clearCalls, 2);
        expect(repo.manifestCalls, 1);
        expect(stateOf(container).requiresRetry, isFalse);
        expect(stateOf(container).isBillingReady, isTrue);
        expect((await failingCache.metadata())!.storeId, 'store-1');
      },
    );
  });
}
