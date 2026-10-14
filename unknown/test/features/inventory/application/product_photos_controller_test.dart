import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/inventory/application/photo_quality.dart';
import 'package:unknown/features/inventory/application/product_photos_controller.dart';
import 'package:unknown/features/inventory/data/product_image_repository.dart';
import 'package:unknown/features/inventory/domain/product_image.dart';

/// A small, valid, sharp JPEG that [preparePhotoForUpload] can decode.
Uint8List testJpeg({int seed = 0}) {
  final image = img.Image(width: 64, height: 64);
  for (var y = 0; y < 64; y++) {
    for (var x = 0; x < 64; x++) {
      final on = (((x + seed) ~/ 8) + (y ~/ 8)).isEven;
      final v = on ? 230 : 40;
      image.setPixelRgb(x, y, v, v, v);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

class FakeProductImageRepository implements ProductImageRepository {
  final uploads = <(String, Uint8List)>[];
  final deletes = <(String, String)>[];
  final fetches = <String>[];
  final reorders = <(String, List<String>)>[];
  var listCalls = 0;

  /// When set, list() waits for it before answering.
  Completer<void>? listGate;

  /// Ids handed out by the next uploads, one per call, while non-empty.
  final uploadIds = <String>[];
  Object? reorderError;

  /// Thrown by the next uploads, one per call, while non-empty.
  final uploadErrors = <Object>[];
  Object? deleteError;
  Object? listError;
  List<ProductImageInfo> existing = [];

  var _nextId = 0;

  @override
  Future<List<ProductImageInfo>> list(String productId) async {
    listCalls++;
    if (listGate case final gate?) await gate.future;
    if (listError case final error?) throw error;
    return existing;
  }

  @override
  Future<ProductImageInfo> upload(String productId, Uint8List jpegBytes) async {
    uploads.add((productId, jpegBytes));
    if (uploadErrors.isNotEmpty) throw uploadErrors.removeAt(0);
    final id = uploadIds.isNotEmpty
        ? uploadIds.removeAt(0)
        : 'img-${_nextId++}';
    return ProductImageInfo(id: id, productId: productId, position: _nextId);
  }

  @override
  Future<Uint8List> fetch(
    String productId,
    String imageId, {
    bool thumbnail = true,
  }) async {
    fetches.add(imageId);
    return testJpeg();
  }

  @override
  Future<List<ProductImageInfo>> reorder(
    String productId,
    List<String> orderedIds,
  ) async {
    reorders.add((productId, orderedIds));
    if (reorderError case final error?) throw error;
    return [
      for (final (i, id) in orderedIds.indexed)
        ProductImageInfo(id: id, productId: productId, position: i),
    ];
  }

  @override
  Future<void> delete(String productId, String imageId) async {
    deletes.add((productId, imageId));
    if (deleteError case final error?) throw error;
  }
}

ProductPhotosController makeController(
  FakeProductImageRepository repository, {
  String? productId,
}) {
  return ProductPhotosController(
    repository: repository,
    productId: productId,
    prepare: (bytes) async => preparePhotoForUpload(bytes),
    assess: (bytes) async => assessPhoto(bytes),
  );
}

void main() {
  test(
    'new product: add keeps photo pending and does not call the repository',
    () async {
      final repo = FakeProductImageRepository();
      final controller = makeController(repo);

      await controller.add(testJpeg());

      expect(controller.slots, hasLength(1));
      expect(controller.slots.single.status, PhotoSlotStatus.pending);
      expect(controller.slots.single.bytes, isNotNull);
      expect(img.decodeJpg(controller.slots.single.bytes!), isNotNull);
      expect(repo.uploads, isEmpty);
      expect(controller.hasFailures, isFalse);
    },
  );

  test('uploadPending uploads in order and marks slots uploaded', () async {
    final repo = FakeProductImageRepository();
    final controller = makeController(repo);
    await controller.add(testJpeg(seed: 1));
    await controller.add(testJpeg(seed: 2));
    final pendingBytes = [for (final s in controller.slots) s.bytes!];

    await controller.uploadPending('p-1');

    expect(repo.uploads.map((u) => u.$1), ['p-1', 'p-1']);
    expect(repo.uploads[0].$2, same(pendingBytes[0]));
    expect(repo.uploads[1].$2, same(pendingBytes[1]));
    expect(
      controller.slots.map((s) => s.status),
      everyElement(PhotoSlotStatus.uploaded),
    );
    expect(controller.slots.map((s) => s.info!.id), ['img-0', 'img-1']);
    expect(controller.slots.map((s) => s.bytes), everyElement(isNull));
  });

  test(
    'failed upload leaves a failed slot and uploadPending does not throw',
    () async {
      final repo = FakeProductImageRepository()
        ..uploadErrors.add(const NetworkUnavailableException());
      final controller = makeController(repo);
      await controller.add(testJpeg(seed: 1));
      await controller.add(testJpeg(seed: 2));

      await expectLater(controller.uploadPending('p-1'), completes);

      expect(controller.slots[0].status, PhotoSlotStatus.failed);
      expect(controller.slots[0].bytes, isNotNull);
      expect(controller.slots[1].status, PhotoSlotStatus.uploaded);
      expect(controller.hasFailures, isTrue);
    },
  );

  test('retry re-uploads a failed slot and succeeds', () async {
    final repo = FakeProductImageRepository()
      ..uploadErrors.add(const ServerUnavailableException());
    final controller = makeController(repo, productId: 'p-1');
    await controller.add(testJpeg());
    expect(controller.slots.single.status, PhotoSlotStatus.failed);
    final failedBytes = controller.slots.single.bytes;

    await controller.retry(controller.slots[0]);

    expect(repo.uploads, hasLength(2));
    expect(repo.uploads.last.$2, same(failedBytes));
    expect(controller.slots.single.status, PhotoSlotStatus.uploaded);
    expect(controller.slots.single.info!.id, 'img-0');
    expect(controller.hasFailures, isFalse);
  });

  test('canAdd is false at five slots', () async {
    final repo = FakeProductImageRepository();
    final controller = makeController(repo);

    for (var i = 0; i < ProductPhotosController.maxPhotos; i++) {
      expect(controller.canAdd, isTrue);
      await controller.add(testJpeg(seed: i));
    }

    expect(controller.slots, hasLength(5));
    expect(controller.canAdd, isFalse);
    await controller.add(testJpeg(seed: 9));
    expect(controller.slots, hasLength(5));
  });

  test('existing product: add uploads immediately', () async {
    final repo = FakeProductImageRepository();
    final controller = makeController(repo, productId: 'p-9');
    final statuses = <PhotoSlotStatus>[];
    controller.addListener(() {
      if (controller.slots.isNotEmpty) {
        statuses.add(controller.slots.single.status);
      }
    });

    await controller.add(testJpeg());

    expect(repo.uploads.single.$1, 'p-9');
    expect(
      statuses,
      containsAllInOrder([PhotoSlotStatus.uploading, PhotoSlotStatus.uploaded]),
    );
    expect(controller.slots.single.status, PhotoSlotStatus.uploaded);
    expect(controller.slots.single.info!.productId, 'p-9');
  });

  test(
    'remove on an uploaded slot calls delete; on a pending slot it does not',
    () async {
      final repo = FakeProductImageRepository();
      final pendingController = makeController(repo);
      await pendingController.add(testJpeg());

      await pendingController.remove(pendingController.slots[0]);

      expect(pendingController.slots, isEmpty);
      expect(repo.deletes, isEmpty);

      final uploadedController = makeController(repo, productId: 'p-1');
      await uploadedController.add(testJpeg());
      final imageId = uploadedController.slots.single.info!.id;

      await uploadedController.remove(uploadedController.slots[0]);

      expect(repo.deletes, [('p-1', imageId)]);
      expect(uploadedController.slots, isEmpty);
    },
  );

  test('a failed delete keeps the slot and records an error', () async {
    final repo = FakeProductImageRepository();
    final controller = makeController(repo, productId: 'p-1');
    await controller.add(testJpeg());
    repo.deleteError = const NetworkUnavailableException();

    await expectLater(controller.remove(controller.slots[0]), completes);

    expect(controller.slots.single.status, PhotoSlotStatus.uploaded);
    expect(controller.lastError, isNotNull);
  });

  test(
    'a 409 image_limit_reached upload marks the slot failed, not crash',
    () async {
      final repo = FakeProductImageRepository()
        ..uploadErrors.add(
          const ConflictException(
            'This product already has 5 photos.',
            'image_limit_reached',
          ),
        );
      final controller = makeController(repo, productId: 'p-1');

      await expectLater(controller.add(testJpeg()), completes);

      expect(controller.slots.single.status, PhotoSlotStatus.failed);
      expect(controller.hasFailures, isTrue);
    },
  );

  test(
    'load lists existing photos as uploaded slots ordered by position',
    () async {
      final repo = FakeProductImageRepository()
        ..existing = const [
          ProductImageInfo(id: 'b', productId: 'p-1', position: 2),
          ProductImageInfo(id: 'a', productId: 'p-1', position: 1),
        ];
      final controller = makeController(repo, productId: 'p-1');

      await controller.load();

      expect(controller.slots.map((s) => s.info!.id), ['a', 'b']);
      expect(
        controller.slots.map((s) => s.status),
        everyElement(PhotoSlotStatus.uploaded),
      );
    },
  );

  test('load failure is swallowed and records an error', () async {
    final repo = FakeProductImageRepository()
      ..listError = const NetworkUnavailableException();
    final controller = makeController(repo, productId: 'p-1');

    await expectLater(controller.load(), completes);

    expect(controller.slots, isEmpty);
    expect(controller.lastError, isNotNull);
  });

  test('a failing preparation falls back to the original bytes', () async {
    final repo = FakeProductImageRepository();
    final controller = ProductPhotosController(
      repository: repo,
      prepare: (_) => Future.error(StateError('decoder crashed')),
      assess: (bytes) async => assessPhoto(bytes),
    );
    final original = testJpeg();

    await controller.add(original);

    expect(controller.slots.single.bytes, same(original));
  });

  test('a failing assessment reports no issues instead of throwing', () async {
    final controller = ProductPhotosController(
      repository: FakeProductImageRepository(),
      prepare: (bytes) async => bytes,
      assess: (_) => Future.error(StateError('decoder crashed')),
    );

    final result = await controller.assess(testJpeg());

    expect(result.isAcceptable, isTrue);
  });

  test('thumbnail futures are cached per image id', () async {
    final repo = FakeProductImageRepository()
      ..existing = const [
        ProductImageInfo(id: 'a', productId: 'p-1', position: 1),
      ];
    final controller = makeController(repo, productId: 'p-1');
    await controller.load();

    final first = controller.thumbnail('a');
    final second = controller.thumbnail('a');
    await first;

    expect(identical(first, second), isTrue);
    expect(repo.fetches, ['a']);
  });

  test('the default seams run the real checks off the UI isolate', () async {
    final controller = ProductPhotosController(
      repository: FakeProductImageRepository(),
    );

    final assessment = await controller.assess(testJpeg());
    await controller.add(testJpeg());

    expect(assessment, isA<PhotoAssessment>());
    expect(img.decodeJpg(controller.slots.single.bytes!), isNotNull);
  });

  test('a photo uploaded while load() is in flight is kept', () async {
    final repo = FakeProductImageRepository()
      ..uploadErrors.add(const NetworkUnavailableException())
      ..existing = const [
        ProductImageInfo(id: 'x0', productId: 'p-1', position: 0),
      ];
    final controller = makeController(repo, productId: 'p-1');
    await controller.add(testJpeg());
    expect(controller.slots.single.status, PhotoSlotStatus.failed);

    final gate = repo.listGate = Completer<void>();
    final loading = controller.load();
    await controller.uploadPending('p-1');
    expect(controller.slots.single.info!.id, 'img-0');
    gate.complete();
    await loading;

    expect(controller.slots.map((s) => s.info?.id), ['x0', 'img-0']);
  });

  test('load drops an uploaded photo the server no longer has', () async {
    final repo = FakeProductImageRepository()
      ..existing = const [
        ProductImageInfo(id: 'a', productId: 'p-1', position: 0),
        ProductImageInfo(id: 'b', productId: 'p-1', position: 1),
      ];
    final controller = makeController(repo, productId: 'p-1');
    await controller.load();
    final firstSlotId = controller.slots.first.id;
    repo.existing = const [
      ProductImageInfo(id: 'a', productId: 'p-1', position: 0),
    ];

    await controller.load();

    expect(controller.slots.map((s) => s.info!.id), ['a']);
    expect(controller.slots.single.id, firstSlotId);
  });

  test('cannot add while load() is in flight', () async {
    final repo = FakeProductImageRepository();
    final controller = makeController(repo, productId: 'p-1');
    final gate = repo.listGate = Completer<void>();

    final loading = controller.load();
    expect(controller.isLoading, isTrue);
    expect(controller.canAdd, isFalse);
    await controller.add(testJpeg());
    expect(controller.slots, isEmpty);

    gate.complete();
    await loading;
    expect(controller.isLoading, isFalse);
    expect(controller.canAdd, isTrue);
  });

  test(
    'remove targets the tapped slot even after load() shifts slots',
    () async {
      final repo = FakeProductImageRepository();
      final controller = makeController(repo, productId: 'p-1');
      await controller.add(testJpeg());
      final tapped = controller.slots.single;
      repo.existing = [
        const ProductImageInfo(id: 'x0', productId: 'p-1', position: 0),
        tapped.info!,
      ];
      await controller.load();
      expect(controller.slots.map((s) => s.info!.id), ['x0', 'img-0']);

      await controller.remove(tapped);

      expect(repo.deletes, [('p-1', 'img-0')]);
      expect(controller.slots.map((s) => s.info!.id), ['x0']);
    },
  );

  test('remove and retry of a slot that is gone do nothing', () async {
    final repo = FakeProductImageRepository();
    final controller = makeController(repo, productId: 'p-1');
    await controller.add(testJpeg());
    final stale = controller.slots.single;
    await controller.remove(stale);
    expect(repo.deletes, hasLength(1));

    await controller.remove(stale);
    await controller.retry(stale);

    expect(repo.deletes, hasLength(1));
    expect(repo.uploads, hasLength(1));
  });

  test(
    'makePrimary moves the photo first and keeps the others in order',
    () async {
      final repo = FakeProductImageRepository()
        ..existing = const [
          ProductImageInfo(id: 'a', productId: 'p-1', position: 0),
          ProductImageInfo(id: 'b', productId: 'p-1', position: 1),
          ProductImageInfo(id: 'c', productId: 'p-1', position: 2),
        ];
      final controller = makeController(repo, productId: 'p-1');
      await controller.load();

      final ok = await controller.makePrimary(controller.slots[2]);

      expect(ok, isTrue);
      expect(repo.reorders.single.$1, 'p-1');
      expect(repo.reorders.single.$2, ['c', 'a', 'b']);
      expect(controller.slots.map((s) => s.info!.id), ['c', 'a', 'b']);
      expect(controller.slots.map((s) => s.info!.position), [0, 1, 2]);
    },
  );

  test('a failed makePrimary changes nothing locally', () async {
    final repo = FakeProductImageRepository()
      ..existing = const [
        ProductImageInfo(id: 'a', productId: 'p-1', position: 0),
        ProductImageInfo(id: 'b', productId: 'p-1', position: 1),
      ]
      ..reorderError = const NetworkUnavailableException();
    final controller = makeController(repo, productId: 'p-1');
    await controller.load();

    final ok = await controller.makePrimary(controller.slots[1]);

    expect(ok, isFalse);
    expect(controller.slots.map((s) => s.info!.id), ['a', 'b']);
  });

  test('makePrimary ignores pending slots', () async {
    final repo = FakeProductImageRepository();
    final controller = makeController(repo);
    await controller.add(testJpeg());

    expect(await controller.makePrimary(controller.slots.single), isFalse);
    expect(repo.reorders, isEmpty);
  });

  test(
    'an upload resolving to an image already shown drops the duplicate',
    () async {
      final repo = FakeProductImageRepository()
        ..uploadIds.addAll(['same', 'same']);
      final controller = makeController(repo);
      await controller.add(testJpeg());
      await controller.add(testJpeg());
      expect(controller.slots, hasLength(2));

      await controller.uploadPending('p-1');

      expect(repo.uploads, hasLength(2));
      expect(controller.slots, hasLength(1));
      expect(controller.slots.single.info!.id, 'same');
      expect(controller.slots.single.status, PhotoSlotStatus.uploaded);
    },
  );
}
