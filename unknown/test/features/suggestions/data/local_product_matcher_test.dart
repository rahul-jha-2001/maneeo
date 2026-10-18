import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/features/suggestions/data/image_embedder.dart';
import 'package:unknown/features/suggestions/data/local_product_matcher.dart';

const dim = 384;
const modelId = 'model-a';

class FakeEmbedder implements ImageEmbedder {
  FakeEmbedder(this.vector, {this.error});
  Float32List vector;
  Object? error;
  @override
  String get modelId => 'model-a';
  @override
  Future<void> warmUp() async {}
  @override
  Future<Float32List> embed(Uint8List jpeg) async {
    if (error != null) throw error!;
    return vector;
  }
}

/// Unit vector with cosine [c] against basis vector e0 (uses e1 for the rest).
Float32List vecWithCosine(double c) {
  final v = Float32List(dim);
  v[0] = c;
  v[1] = math.sqrt(1 - c * c);
  return v;
}

Float32List basis0() => Float32List(dim)..[0] = 1;

Uint8List bytesOf(Float32List v) =>
    v.buffer.asUint8List(v.offsetInBytes, v.lengthInBytes);

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 10, 1);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();
    await db
        .into(db.syncMetadata)
        .insert(
          SyncMetadataCompanion.insert(id: const Value(1), storeId: 'store-1'),
        );
  });
  tearDown(() => db.close());

  Future<void> product(
    String id, {
    String? barcode,
    bool active = true,
    String? name,
  }) => db
      .into(db.products)
      .insert(
        ProductsCompanion.insert(
          id: id,
          barcode: Value(barcode),
          name: name ?? 'P-$id',
          costPricePaise: 1,
          defaultSellingPricePaise: 1,
          baseUnit: 'gram',
          isActive: Value(active),
          createdAt: now,
          updatedAt: now,
        ),
      );

  Future<void> pack(String productId, {String? barcode, bool active = true}) =>
      db
          .into(db.sellingOptions)
          .insert(
            SellingOptionsCompanion.insert(
              id: 'so-$productId-${barcode ?? 'x'}-$active',
              productId: productId,
              label: 'pack',
              baseUnitsPerInputUnit: 1,
              pricePaise: 1,
              pricedBaseQuantity: 1,
              sortOrder: 0,
              barcode: Value(barcode),
              isActive: Value(active),
            ),
          );

  Future<void> emb(
    String imageId,
    String productId,
    Uint8List bytes, {
    String model = modelId,
    int dimension = dim,
  }) => db
      .into(db.productEmbeddings)
      .insert(
        ProductEmbeddingsCompanion.insert(
          imageId: imageId,
          productId: productId,
          modelId: model,
          dimension: dimension,
          vector: bytes,
        ),
      );

  LocalProductMatcher matcher([
    FakeEmbedder? e,
    String? Function()? selectedStoreId,
  ]) => LocalProductMatcher(
    database: db,
    embedder: e ?? FakeEmbedder(basis0()),
    selectedStoreId: selectedStoreId ?? () => 'store-1',
  );

  final jpeg = Uint8List(1);

  group('store guard', () {
    Future<void> seed() async {
      await product('a');
      await emb('a1', 'a', bytesOf(vecWithCosine(0.9)));
    }

    test('matching stamp ranks normally', () async {
      await seed();
      expect((await matcher().match(jpeg)).single.productId, 'a');
    });

    test('stamp for another store is unavailable', () async {
      await seed();
      await expectLater(
        matcher(null, () => 'store-2').match(jpeg),
        throwsA(isA<LocalMatchUnavailable>()),
      );
    });

    test('missing SyncMetadata row is unavailable', () async {
      await seed();
      await db.delete(db.syncMetadata).go();
      await expectLater(
        matcher().match(jpeg),
        throwsA(isA<LocalMatchUnavailable>()),
      );
    });

    test('null selected store is unavailable', () async {
      await seed();
      await expectLater(
        matcher(null, () => null).match(jpeg),
        throwsA(isA<LocalMatchUnavailable>()),
      );
    });
  });

  test('a score of exactly minScore is kept', () async {
    await product('a');
    // 0.5 is exactly representable, so the dot with e0 is exactly 0.5.
    final v = Float32List(dim)..[0] = 0.5;
    await emb('a1', 'a', bytesOf(v));
    final r = await matcher().match(jpeg);
    expect(r.single.score, 0.5);
  });

  test('an orphan embedding counts as a vector but is not returned', () async {
    await emb('o1', 'missing-product', bytesOf(vecWithCosine(0.9)));
    expect(await matcher().match(jpeg), isEmpty);
  });

  test('equal scores order by productId, then lowest imageId', () async {
    await product('b');
    await product('a');
    await emb('b1', 'b', bytesOf(vecWithCosine(0.8)));
    await emb('a2', 'a', bytesOf(vecWithCosine(0.8)));
    await emb('a1', 'a', bytesOf(vecWithCosine(0.8)));
    final r = await matcher().match(jpeg);
    expect(r.map((s) => s.productId), ['a', 'b']);
    expect(r[0].primaryImageId, 'a1');
  });

  test('ranks by cosine and returns best score per product', () async {
    await product('a');
    await product('b');
    await emb('a1', 'a', bytesOf(vecWithCosine(0.6)));
    await emb('a2', 'a', bytesOf(vecWithCosine(0.9)));
    await emb('b1', 'b', bytesOf(vecWithCosine(0.7)));
    final r = await matcher().match(jpeg);
    expect(r.map((s) => s.productId), ['a', 'b']);
    expect(r[0].primaryImageId, 'a2');
    expect(r[0].score, closeTo(0.9, 1e-5));
    expect(r[0].name, 'P-a');
    expect(r[1].primaryImageId, 'b1');
  });

  test('excludes products with a barcode, with a pack barcode (active or not), '
      'and inactive products', () async {
    await product('ok');
    await product('bc', barcode: '123');
    await product('inactive', active: false);
    await product('packbc');
    await pack('packbc', barcode: '999');
    await product('packinactive');
    await pack('packinactive', barcode: '888', active: false);
    await product('emptybc', barcode: '');
    for (final id in [
      'ok',
      'bc',
      'inactive',
      'packbc',
      'packinactive',
      'emptybc',
    ]) {
      await emb('i-$id', id, bytesOf(vecWithCosine(0.9)));
    }
    final r = await matcher().match(jpeg);
    expect(r.map((s) => s.productId).toSet(), {'ok', 'emptybc'});
  });

  test('ignores vectors of another model id', () async {
    await product('a');
    await product('b');
    await emb('a1', 'a', bytesOf(vecWithCosine(0.9)));
    await emb('b1', 'b', bytesOf(vecWithCosine(0.95)), model: 'other');
    final r = await matcher().match(jpeg);
    expect(r.map((s) => s.productId), ['a']);
  });

  test(
    'drops scores below minScore and returns empty without throwing',
    () async {
      await product('a');
      await emb('a1', 'a', bytesOf(vecWithCosine(0.3)));
      expect(await matcher().match(jpeg), isEmpty);
    },
  );

  test('returns at most 5', () async {
    for (var i = 0; i < 8; i++) {
      await product('p$i');
      await emb('i$i', 'p$i', bytesOf(vecWithCosine(0.6 + i * 0.03)));
    }
    final r = await matcher().match(jpeg);
    expect(r, hasLength(5));
    expect(r.first.productId, 'p7');
  });

  test('skips a vector of the wrong length or non-finite values', () async {
    await product('a');
    await product('short');
    await product('nan');
    await emb('a1', 'a', bytesOf(vecWithCosine(0.9)));
    await emb('s1', 'short', Uint8List(8));
    final nan = Float32List(dim)..[0] = double.nan;
    await emb('n1', 'nan', bytesOf(nan));
    final r = await matcher().match(jpeg);
    expect(r.map((s) => s.productId), ['a']);
  });

  test('handles a blob that is not 4-byte aligned', () async {
    await product('a');
    final padded = Uint8List(dim * 4 + 1)
      ..setRange(1, dim * 4 + 1, bytesOf(vecWithCosine(0.8)));
    await emb('a1', 'a', Uint8List.sublistView(padded, 1));
    final r = await matcher().match(jpeg);
    expect(r.single.score, closeTo(0.8, 1e-5));
  });

  test('throws LocalMatchUnavailable when the table has no vectors for the '
      'bundled model id', () async {
    await expectLater(
      matcher().match(jpeg),
      throwsA(isA<LocalMatchUnavailable>()),
    );
    await product('a');
    await emb('a1', 'a', bytesOf(vecWithCosine(0.9)), model: 'other');
    await expectLater(
      matcher().match(jpeg),
      throwsA(isA<LocalMatchUnavailable>()),
    );
  });

  test('throws LocalMatchUnavailable when the embedder throws '
      'ModelUnavailableException', () async {
    final e = FakeEmbedder(
      basis0(),
      error: const ModelUnavailableException('no model'),
    );
    await expectLater(
      matcher(e).match(jpeg),
      throwsA(isA<LocalMatchUnavailable>()),
    );
  });

  test('other embedder errors propagate unchanged', () async {
    final e = FakeEmbedder(
      basis0(),
      error: const EmbeddingFailedException('boom'),
    );
    await expectLater(
      matcher(e).match(jpeg),
      throwsA(isA<EmbeddingFailedException>()),
    );
  });

  test('ranks ~2000 vectors quickly', () async {
    final rnd = math.Random(1);
    await db.batch((b) {
      for (var i = 0; i < 2000; i++) {
        b.insert(
          db.products,
          ProductsCompanion.insert(
            id: 'p$i',
            name: 'P$i',
            costPricePaise: 1,
            defaultSellingPricePaise: 1,
            baseUnit: 'gram',
            createdAt: now,
            updatedAt: now,
          ),
        );
        final v = Float32List(dim);
        var n = 0.0;
        for (var j = 0; j < dim; j++) {
          v[j] = rnd.nextDouble() - 0.5;
          n += v[j] * v[j];
        }
        n = math.sqrt(n);
        for (var j = 0; j < dim; j++) {
          v[j] /= n;
        }
        b.insert(
          db.productEmbeddings,
          ProductEmbeddingsCompanion.insert(
            imageId: 'i$i',
            productId: 'p$i',
            modelId: modelId,
            dimension: dim,
            vector: bytesOf(v),
          ),
        );
      }
    });
    final sw = Stopwatch()..start();
    final r = await matcher(FakeEmbedder(basis0())).match(jpeg);
    sw.stop();
    // ignore: avoid_print
    print(
      'match over 2000 vectors: ${sw.elapsedMilliseconds} ms '
      '(${r.length} results)',
    );
    expect(sw.elapsedMilliseconds, lessThan(1000));
  });
}
