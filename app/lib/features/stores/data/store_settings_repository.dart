import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';

/// Repository for store-wide owner settings.
abstract interface class StoreSettingsRepository {
  /// Updates the current store's stock policy when recorded stock runs out.
  Future<void> updateStockPolicy({
    required StockPolicy stockPolicy,
    required String idempotencyKey,
  });
}

class RemoteStoreSettingsRepository implements StoreSettingsRepository {
  const RemoteStoreSettingsRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<void> updateStockPolicy({
    required StockPolicy stockPolicy,
    required String idempotencyKey,
  }) async {
    await apiClient.put(
      '/api/v1/stores/current/stock-policy',
      body: {'stock_policy': stockPolicy.apiValue},
      idempotencyKey: idempotencyKey,
      includeStoreContext: true,
    );
  }
}
