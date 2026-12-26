import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/features/suggestions/data/image_embedder.dart';
import 'package:maneeo/features/suggestions/domain/product_suggestion.dart';

/// The local embedding cache cannot answer this request (no vectors for the
/// embedder's model, or the model itself is unavailable). Callers fall back to
/// the backend. An empty result list is NOT this: it is a real answer.
final class LocalMatchUnavailable implements Exception {
  const LocalMatchUnavailable(this.reason);
  final String reason;

  @override
  String toString() => 'LocalMatchUnavailable: $reason';
}

/// Ranks a photo against the cached product-image embeddings, mirroring
/// `match` in store/backend/src/visual/matcher.py. Holds no mutable state, so
/// overlapping calls are safe.
final class LocalProductMatcher {
  LocalProductMatcher({
    required this.database,
    required this.embedder,
    required this.selectedStoreId,
    this.minScore = 0.5,
    this.k = 5,
  });

  static const int _dimension = 384;

  final AppDatabase database;
  final ImageEmbedder embedder;

  /// The store the app is currently scoped to, read at match time. The cache
  /// is only trusted when its store stamp equals this, so a failed cache clear
  /// can never answer with another store's products.
  final String? Function() selectedStoreId;
  final double minScore;
  final int k;

  // One pass over every vector of this model. Eligibility (active, no
  // barcode, no active barcoded pack) is a SQL flag so that "no vectors for
  // this model" stays distinguishable from "none eligible".
  // A pack barcode counts even when the option is inactive: the backend
  // exports it from the still-active assignment (deactivating an option never
  // releases its barcode) and visual/matcher.py excludes on any active
  // assignment, so the option's own is_active is deliberately not checked.
  static const String _sql = '''
SELECT e.image_id AS image_id, e.product_id AS product_id,
       e.dimension AS dimension, e.vector AS vector, p.name AS name,
       (p.id IS NOT NULL
        AND p.is_active = 1
        AND (p.barcode IS NULL OR p.barcode = '')
        AND NOT EXISTS (
          SELECT 1 FROM selling_options s
          WHERE s.product_id = p.id
            AND s.barcode IS NOT NULL AND s.barcode <> '')
       ) AS eligible
FROM product_embeddings e
LEFT JOIN products p ON p.id = e.product_id
WHERE e.model_id = ?
''';

  Future<List<ProductSuggestion>> match(Uint8List jpeg) async {
    final Float32List query;
    try {
      query = await embedder.embed(jpeg);
    } on ModelUnavailableException catch (e) {
      throw LocalMatchUnavailable(e.message);
    }
    if (query.length != _dimension) {
      throw StateError('Embedder returned ${query.length} dims');
    }

    final stamp = await (database.select(
      database.syncMetadata,
    )..where((t) => t.id.equals(1))).getSingleOrNull();
    final selected = selectedStoreId();
    if (stamp == null || selected == null || stamp.storeId != selected) {
      throw const LocalMatchUnavailable('cache store mismatch');
    }

    final rows = await database
        .customSelect(
          _sql,
          variables: [Variable<String>(embedder.modelId)],
          readsFrom: {
            database.productEmbeddings,
            database.products,
            database.sellingOptions,
          },
        )
        .get();
    if (rows.isEmpty) {
      throw LocalMatchUnavailable(
        'No cached embeddings for model ${embedder.modelId}',
      );
    }

    final best = <String, _Best>{};
    for (final row in rows) {
      if (row.read<int>('eligible') != 1) continue;
      if (row.read<int>('dimension') != _dimension) continue;
      final blob = row.read<Uint8List>('vector');
      if (blob.length != _dimension * 4) continue;
      // ByteData.view honours the blob's offset and needs no 4-byte
      // alignment (a Float32List view of a Drift blob may be misaligned and
      // throw), and avoids copying every blob.
      final data = ByteData.view(
        blob.buffer,
        blob.offsetInBytes,
        blob.lengthInBytes,
      );
      var dot = 0.0;
      for (var i = 0; i < _dimension; i++) {
        dot += query[i] * data.getFloat32(i * 4, Endian.little);
      }
      if (!dot.isFinite) continue;
      final productId = row.read<String>('product_id');
      final imageId = row.read<String>('image_id');
      final current = best[productId];
      // Equal scores within a product keep the lowest imageId so the pick does
      // not depend on row order.
      if (current == null ||
          dot > current.score ||
          (dot == current.score && imageId.compareTo(current.imageId) < 0)) {
        best[productId] = _Best(dot, imageId, row.read<String>('name'));
      }
    }

    final ranked = best.entries.where((e) => e.value.score >= minScore).toList()
      ..sort((a, b) {
        final byScore = b.value.score.compareTo(a.value.score);
        return byScore != 0 ? byScore : a.key.compareTo(b.key);
      });
    return [
      for (final e in ranked.take(k))
        ProductSuggestion(
          productId: e.key,
          name: e.value.name,
          primaryImageId: e.value.imageId,
          score: e.value.score,
        ),
    ];
  }
}

final class _Best {
  const _Best(this.score, this.imageId, this.name);
  final double score;
  final String imageId;
  final String name;
}
