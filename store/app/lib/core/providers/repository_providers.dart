import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/config/app_config.dart';
import 'package:maneeo/core/database/database_provider.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/core/storage/product_image_store.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/data/auth_gateway.dart';
import 'package:maneeo/features/auth/data/onboarding_preferences.dart';
import 'package:maneeo/features/auth/data/store_users_repository.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/application/billing_controller.dart';
import 'package:maneeo/features/billing/data/billing_catalog_reader.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/data/customer_repository.dart';
import 'package:maneeo/features/billing/data/local_first_billing_repository.dart';
import 'package:maneeo/features/billing/data/payment_profile_repository.dart';
import 'package:maneeo/features/billing/data/remote_billing_repository.dart';
import 'package:maneeo/features/billing/data/remote_customer_repository.dart';
import 'package:maneeo/features/billing/data/remote_payment_profile_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/inventory/application/inventory_controller.dart';
import 'package:maneeo/features/inventory/application/product_photos_controller.dart';
import 'package:maneeo/features/inventory/data/product_image_repository.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/data/remote_product_repository.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/offline/data/device_identity_store.dart';
import 'package:maneeo/features/orders/data/orders_repository.dart';
import 'package:maneeo/features/orders/data/remote_orders_repository.dart';
import 'package:maneeo/features/offline/data/draft_outbox_store.dart';
import 'package:maneeo/features/offline/data/offline_session_store.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:maneeo/features/stores/data/store_settings_repository.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';
import 'package:maneeo/features/sync/domain/sync_models.dart';

// Exposes the persistent device database provider alongside the rest of the
// app's providers so the sync feature can consume it (see Task 8).
export 'package:maneeo/core/database/database_provider.dart';

final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});

final authGatewayProvider = Provider<AuthGateway>((ref) {
  return FirebaseAuthGateway();
});

final onboardingPreferencesProvider = Provider<OnboardingPreferences>((ref) {
  return SharedPreferencesOnboardingPreferences();
});

final cameraDisclosurePreferencesProvider =
    Provider<CameraDisclosurePreferences>((ref) {
      return SharedPreferencesCameraDisclosurePreferences();
    });

class SelectedStoreIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setStoreId(String? id) => state = id;
}

final selectedStoreIdProvider =
    NotifierProvider<SelectedStoreIdNotifier, String?>(
      SelectedStoreIdNotifier.new,
    );

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

/// The current store's stock policy from the ready session, defaulting to
/// [StockPolicy.warn] when no session is ready.
final currentStockPolicyProvider = Provider<StockPolicy>((ref) {
  final session = ref.watch(sessionControllerProvider);
  return session is SessionReady
      ? session.selectedStore.stockPolicy
      : StockPolicy.warn;
});

/// The selected store's cached authorization window.
///
/// The single boundary for caching, evaluating, and erasing local authorization
/// (store-owned erasure is delegated to the one [SyncCache] owner of the table
/// list).
final offlineSessionStoreProvider = Provider<OfflineSessionStore>((ref) {
  return OfflineSessionStore(
    ref.watch(appDatabaseProvider),
    ref.watch(syncCacheProvider),
  );
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  final authGateway = ref.watch(authGatewayProvider);

  return ApiClient(
    config: config,
    tokenProvider: ({bool forceRefresh = false}) {
      return authGateway.getIdToken(forceRefresh: forceRefresh);
    },
    storeIdProvider: () {
      return ref.read(selectedStoreIdProvider);
    },
    onSessionExpired: () {
      ref.read(sessionControllerProvider.notifier).signOut();
    },
    onPermissionDenied: () {
      ref.read(sessionControllerProvider.notifier).bootstrap();
    },
  );
});

final storeUsersRepositoryProvider = Provider<StoreUsersRepository>((ref) {
  return RemoteStoreUsersRepository(apiClient: ref.watch(apiClientProvider));
});

final storeSettingsRepositoryProvider = Provider<StoreSettingsRepository>((
  ref,
) {
  return RemoteStoreSettingsRepository(apiClient: ref.watch(apiClientProvider));
});

final productImageRepositoryProvider = Provider<ProductImageRepository>((ref) {
  return RemoteProductImageRepository(apiClient: ref.watch(apiClientProvider));
});

typedef PhotoCapture = Future<Uint8List?> Function({required bool camera});

/// Null when the platform cannot capture; the app entry point overrides it.
final photoCaptureProvider = Provider<PhotoCapture?>((ref) => null);

/// Builds the product form's photos controller. Tests override it to run the
/// photo checks synchronously instead of on a background isolate.
final productPhotosControllerFactoryProvider =
    Provider<ProductPhotosController Function(String? productId)>((ref) {
      final repository = ref.watch(productImageRepositoryProvider);
      final invalidateDatasets = ref.watch(syncDatasetInvalidationProvider);
      return (productId) => ProductPhotosController(
        repository: repository,
        productId: productId,
        invalidateDatasets: invalidateDatasets,
      );
    });

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return RemoteProductRepository(apiClient: ref.watch(apiClientProvider));
});

/// Marks the named device-cache datasets stale after a confirmed remote
/// mutation and schedules one coalesced [SyncReason.mutation] check (§12.4).
///
/// Invalidation never erases valid cached rows: it records that a manifest
/// confirmation is due. Application controllers receive this callback at their
/// construction boundary rather than reaching for the sync coordinator
/// themselves.
final syncDatasetInvalidationProvider =
    Provider<void Function(Set<SyncDataset>)>((ref) {
      return (datasets) {
        ref.read(syncControllerProvider.notifier).invalidate(datasets);
      };
    });

/// Billing's local-only catalogue reader, backed by the device cache.
///
/// Billing scan/search/suggestion/line-edit reads go through this boundary.
/// Inventory and product management keep using [productRepositoryProvider].
final billingCatalogReaderProvider = Provider<BillingCatalogReader>((ref) {
  return DriftBillingCatalogReader(
    ref.watch(appDatabaseProvider),
    selectedStoreId: ref.watch(selectedStoreIdProvider),
  );
});

/// Local product search for the Billing search sheet.
final billingProductSearchProvider =
    FutureProvider.family<List<Product>, String>((ref, query) async {
      ref.watch(selectedStoreIdProvider);
      return ref.watch(billingCatalogReaderProvider).search(query);
    });

/// The installation's persistent device identity and sequence allocator.
final deviceIdentityStoreProvider = Provider<DeviceIdentityStore>((ref) {
  return DeviceIdentityStore(ref.watch(appDatabaseProvider));
});

/// The atomic local draft projection/outbox writer.
final draftOutboxStoreProvider = Provider<DraftOutboxStore>((ref) {
  return DraftOutboxStore(
    ref.watch(appDatabaseProvider),
    ref.watch(deviceIdentityStoreProvider),
  );
});

/// The remote adapter used only for online-only work: checkout, history, and
/// draft-sync network calls.
final remoteBillingRepositoryProvider = Provider<RemoteBillingRepository>((
  ref,
) {
  return RemoteBillingRepository(apiClient: ref.watch(apiClientProvider));
});

/// Billing's draft boundary. Draft reads and mutations are local-first; only
/// checkout and history reach the network.
final billingRepositoryProvider = Provider<BillingRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (!config.offlineDraftsEnabled) {
    return ref.watch(remoteBillingRepositoryProvider);
  }
  return LocalFirstBillingRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(draftOutboxStoreProvider),
    ref.watch(offlineSessionStoreProvider),
    ref.watch(remoteBillingRepositoryProvider),
    currentStoreId: () => ref.read(selectedStoreIdProvider),
    currentFirebaseUid: () {
      final session = ref.read(sessionControllerProvider);
      return session is SessionReady ? session.user.firebaseUid : null;
    },
    deviceIdentityStore: ref.watch(deviceIdentityStoreProvider),
    synchronizeForCheckout: ref.watch(checkoutSynchronizerProvider),
    onCheckoutCompleted: () {
      ref.read(syncDatasetInvalidationProvider)({SyncDataset.stock});
    },
    onLocalMutationCommitted: (billId) {
      // The local commit already succeeded; draft sync and any transport
      // failure are advisory and must never surface as a mutation failure.
      // Pushed after a short pause, so a run of scans is one request.
      ref
          .read(draftSyncControllerProvider.notifier)
          .scheduleAfterLocalChange(billId);
    },
  );
});

final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  return RemoteCustomerRepository(apiClient: ref.watch(apiClientProvider));
});

final paymentProfileRepositoryProvider = Provider<PaymentProfileRepository>((
  ref,
) {
  return RemotePaymentProfileRepository(
    apiClient: ref.watch(apiClientProvider),
  );
});

final billingDraftsProvider = FutureProvider<List<Bill>>((ref) async {
  ref.watch(selectedStoreIdProvider);
  final page = await ref.watch(billingRepositoryProvider).listDrafts();
  return page.items;
});

/// Live local draft projections, re-emitted for every Drift commit.
final billingDraftsStreamProvider = StreamProvider<List<Bill>>((ref) {
  ref.watch(selectedStoreIdProvider);
  return ref.watch(billingRepositoryProvider).watchDrafts();
});

final billingControllerProvider = Provider<BillingController>((ref) {
  return BillingController(
    billingRepository: ref.watch(billingRepositoryProvider),
    catalogReader: ref.watch(billingCatalogReaderProvider),
    invalidateDrafts: () => ref.invalidate(billingDraftsProvider),
  );
});

final productImageStoreProvider = Provider<ProductImageStore>((ref) {
  return ProductImageStore();
});

// Photo upload deferred per spec section 3.4 & 66
final productPhotoPickerProvider = Provider<Future<String?> Function()?>((ref) {
  return null;
});

final inventoryProductsProvider = FutureProvider.family<List<Product>, String>((
  ref,
  query,
) async {
  ref.watch(selectedStoreIdProvider);
  return ref.watch(productRepositoryProvider).listProducts(query: query);
});

/// Products the shopkeeper stopped carrying (reversible; nothing is deleted).
final inactiveProductsProvider = FutureProvider<List<Product>>((ref) async {
  ref.watch(selectedStoreIdProvider);
  return ref
      .watch(productRepositoryProvider)
      .listProducts(status: ProductListStatus.inactive);
});

/// Active products whose recorded stock is below zero, most negative first.
final belowZeroProductsProvider = FutureProvider.autoDispose<List<Product>>((
  ref,
) async {
  ref.watch(selectedStoreIdProvider);
  final repository = ref.watch(productRepositoryProvider);
  // The server pages the list; read every page so no product below zero is
  // hidden. The cap only guards against a server that never stops paging.
  const pageSize = 100;
  const maxPages = 10;
  final products = <Product>[];
  for (var page = 0; page < maxPages; page++) {
    final batch = await repository.listProducts(
      status: ProductListStatus.negative,
      limit: pageSize,
      offset: page * pageSize,
    );
    products.addAll(batch);
    if (batch.length < pageSize) break;
  }
  return products;
});

final productLedgerProvider =
    FutureProvider.family<List<StockTransaction>, String>((
      ref,
      productId,
    ) async {
      ref.watch(selectedStoreIdProvider);
      return ref
          .watch(productRepositoryProvider)
          .listStockTransactions(productId);
    });

final inventoryControllerProvider = Provider<InventoryController>((ref) {
  return InventoryController(
    repository: ref.watch(productRepositoryProvider),
    imageStore: ref.watch(productImageStoreProvider),
    invalidateProducts: () {
      ref.invalidate(inventoryProductsProvider);
      ref.invalidate(inactiveProductsProvider);
      ref.invalidate(belowZeroProductsProvider);
      ref.invalidate(productLedgerProvider);
    },
    invalidateDatasets: ref.watch(syncDatasetInvalidationProvider),
  );
});

final ordersRepositoryProvider = Provider<OrdersRepository>((ref) {
  return RemoteOrdersRepository(apiClient: ref.watch(apiClientProvider));
});
