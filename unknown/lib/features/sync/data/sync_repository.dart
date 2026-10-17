import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/sync/domain/sync_models.dart';

/// Reads the server's authoritative sync snapshots.
///
/// Implementations must fully parse and validate a payload (including the
/// store safety check) before returning it; callers apply snapshots to the
/// device cache only after those checks pass.
abstract interface class SyncRepository {
  Future<SyncManifest> getManifest({required String expectedStoreId});

  Future<CatalogSnapshot> getCatalog({required String expectedStoreId});

  Future<StockSnapshot> getStock({required String expectedStoreId});

  Future<EmbeddingSnapshot> getEmbeddings({
    required String expectedStoreId,
    int? expectedDimension,
  });
}

/// [SyncRepository] backed by the existing [ApiClient] and `/api/v1/sync/*`.
///
/// No ETag/304 handling is used: the manifest revisions already prevent
/// unnecessary snapshot requests, matching spec section 10.
class RemoteSyncRepository implements SyncRepository {
  RemoteSyncRepository(this.apiClient);

  static const manifestPath = '/api/v1/sync/manifest';
  static const catalogPath = '/api/v1/sync/catalog';
  static const stockPath = '/api/v1/sync/stock';
  static const embeddingsPath = '/api/v1/sync/embeddings';

  final ApiClient apiClient;

  @override
  Future<SyncManifest> getManifest({required String expectedStoreId}) async {
    final response = await apiClient.get(manifestPath);
    return SyncManifest.fromJson(
      _asJsonObject(response, 'manifest'),
      expectedStoreId: expectedStoreId,
    );
  }

  @override
  Future<CatalogSnapshot> getCatalog({required String expectedStoreId}) async {
    final response = await apiClient.get(catalogPath);
    return CatalogSnapshot.fromJson(
      _asJsonObject(response, 'catalog'),
      expectedStoreId: expectedStoreId,
    );
  }

  @override
  Future<StockSnapshot> getStock({required String expectedStoreId}) async {
    final response = await apiClient.get(stockPath);
    return StockSnapshot.fromJson(
      _asJsonObject(response, 'stock'),
      expectedStoreId: expectedStoreId,
    );
  }

  @override
  Future<EmbeddingSnapshot> getEmbeddings({
    required String expectedStoreId,
    int? expectedDimension,
  }) async {
    final response = await apiClient.get(embeddingsPath);
    return EmbeddingSnapshot.fromJson(
      _asJsonObject(response, 'embeddings'),
      expectedStoreId: expectedStoreId,
      expectedDimension: expectedDimension,
    );
  }

  Map<String, dynamic> _asJsonObject(dynamic response, String dataset) {
    if (response is! Map<String, dynamic>) {
      throw SyncPayloadException(
        'Unexpected $dataset response shape: expected a JSON object.',
      );
    }
    return response;
  }
}
