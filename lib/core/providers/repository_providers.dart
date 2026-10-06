import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/storage/product_image_store.dart';
import 'package:unknown/features/billing/application/billing_controller.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase(driftDatabase(name: 'unknown'));
  ref.onDispose(database.close);
  return database;
});

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return DriftProductRepository(ref.watch(appDatabaseProvider));
});

final billingRepositoryProvider = Provider<BillingRepository>((ref) {
  return DriftBillingRepository(ref.watch(appDatabaseProvider));
});

final billingDraftsProvider = StreamProvider<List<Bill>>((ref) {
  return ref.watch(billingRepositoryProvider).watchDrafts();
});

final billingControllerProvider = Provider<BillingController>((ref) {
  return BillingController(
    billingRepository: ref.watch(billingRepositoryProvider),
    productRepository: ref.watch(productRepositoryProvider),
  );
});

final productImageStoreProvider = Provider<ProductImageStore>((ref) {
  return ProductImageStore();
});

final productPhotoPickerProvider = Provider<Future<String?> Function()>((ref) {
  final picker = ImagePicker();
  return () async {
    final image = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      maxWidth: 1600,
    );
    return image?.path;
  };
});

final inventoryProductsProvider = StreamProvider.family<List<Product>, String>((
  ref,
  query,
) {
  return ref.watch(productRepositoryProvider).watchProducts(query: query);
});

final inventoryControllerProvider = Provider<InventoryController>((ref) {
  return InventoryController(
    repository: ref.watch(productRepositoryProvider),
    imageStore: ref.watch(productImageStoreProvider),
    invalidateProducts: () => ref.invalidate(inventoryProductsProvider),
  );
});
