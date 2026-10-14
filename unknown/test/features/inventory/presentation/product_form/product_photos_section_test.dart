import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/inventory/application/photo_quality.dart';
import 'package:unknown/features/inventory/application/product_photos_controller.dart';
import 'package:unknown/features/inventory/domain/product_image.dart';
import 'package:unknown/features/inventory/presentation/product_form/post_save_stock_sheet.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_photos_section.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';

import '../../application/product_photos_controller_test.dart'
    show FakeProductImageRepository, testJpeg;
import '../inventory_page_test.dart' show FakeProductRepository;

Uint8List _blurryJpeg() {
  final flat = img.Image(width: 64, height: 64)
    ..clear(img.ColorRgb8(128, 128, 128));
  return Uint8List.fromList(img.encodeJpg(flat, quality: 90));
}

List<ProductImageInfo> _existing(int count) => [
  for (var i = 0; i < count; i++)
    ProductImageInfo(id: 'img-x$i', productId: 'p-1', position: i + 1),
];

ProductPhotosController _controller(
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

PhotoCapture _captureReturning(Uint8List Function() bytes) {
  return ({required bool camera}) async => bytes();
}

extension on WidgetTester {
  Future<void> pumpSection(
    ProductPhotosController controller, {
    bool canWrite = true,
    PhotoCapture? capture,
  }) async {
    await pumpWidget(
      ProviderScope(
        overrides: [photoCaptureProvider.overrideWithValue(capture)],
        child: MaterialApp(
          home: Scaffold(
            body: ProductPhotosSection(
              controller: controller,
              canWrite: canWrite,
            ),
          ),
        ),
      ),
    );
    await pumpAndSettle();
  }

  Future<void> addPhotoWithCamera() async {
    await tap(find.byKey(addProductPhotoKey));
    await pumpAndSettle();
    await tap(find.text('Take photo'));
    await pumpAndSettle();
  }
}

class _ReadySession extends SessionController {
  _ReadySession(this._state);

  final SessionState _state;

  @override
  SessionState build() => _state;
}

SessionState _sessionWith(Set<String> permissions) {
  return SessionReady(
    user: UserProfile(
      id: 'u-1',
      firebaseUid: 'fb-1',
      phoneNumber: '+919800000000',
      displayName: 'Staff',
      isActive: true,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ),
    selectedStore: StoreMembershipSummary(
      storeId: 's-1',
      storeName: 'Store',
      isOwner: false,
      roles: const {'inventory'},
      permissions: permissions,
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: DateTime.utc(2026),
    ),
    allStores: const [],
  );
}

void main() {
  group('ProductPhotosSection', () {
    testWidgets('shows an Add photo tile when editable and under the cap', (
      tester,
    ) async {
      final controller = _controller(FakeProductImageRepository());
      await tester.pumpSection(
        controller,
        capture: _captureReturning(testJpeg),
      );

      expect(find.text('Photos'), findsOneWidget);
      expect(
        find.text(
          'Pack front, filling the frame, plain background if you can.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(addProductPhotoKey), findsOneWidget);
    });

    testWidgets('hides the Add photo tile at five photos', (tester) async {
      final repo = FakeProductImageRepository()..existing = _existing(5);
      final controller = _controller(repo, productId: 'p-1');
      await controller.load();

      await tester.pumpSection(
        controller,
        capture: _captureReturning(testJpeg),
      );

      expect(find.byKey(productPhotoTileKey), findsNWidgets(5));
      expect(find.byKey(addProductPhotoKey), findsNothing);
    });

    testWidgets(
      'is read-only without catalog.write: thumbnails, no add or delete',
      (tester) async {
        final repo = FakeProductImageRepository()..existing = _existing(2);
        final controller = _controller(repo, productId: 'p-1');
        await controller.load();

        await tester.pumpSection(
          controller,
          canWrite: false,
          capture: _captureReturning(testJpeg),
        );

        expect(find.byKey(productPhotoTileKey), findsNWidgets(2));
        expect(find.byKey(addProductPhotoKey), findsNothing);
        expect(find.byKey(deleteProductPhotoKey), findsNothing);
        expect(repo.fetches, unorderedEquals(['img-x0', 'img-x1']));
      },
    );

    testWidgets(
      'blurry photo shows a retake warning with a Use anyway action',
      (tester) async {
        final repo = FakeProductImageRepository();
        final controller = _controller(repo);
        var captures = 0;
        await tester.pumpSection(
          controller,
          capture: ({required bool camera}) async {
            captures++;
            return _blurryJpeg();
          },
        );

        await tester.addPhotoWithCamera();

        expect(find.text('Photo looks blurry'), findsOneWidget);
        expect(find.text('Retake'), findsOneWidget);
        expect(find.byKey(useAnywayPhotoKey), findsOneWidget);
        expect(controller.slots, isEmpty);

        // Retake opens the camera again and warns again for the same photo.
        await tester.tap(find.text('Retake'));
        await tester.pumpAndSettle();
        expect(captures, 2);
        expect(find.text('Photo looks blurry'), findsOneWidget);
        expect(controller.slots, isEmpty);
      },
    );

    testWidgets('Use anyway adds the photo', (tester) async {
      final repo = FakeProductImageRepository();
      final controller = _controller(repo);
      await tester.pumpSection(
        controller,
        capture: _captureReturning(_blurryJpeg),
      );

      await tester.addPhotoWithCamera();
      await tester.tap(find.byKey(useAnywayPhotoKey));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(controller.slots.single.status, PhotoSlotStatus.pending);
      expect(find.byKey(productPhotoTileKey), findsOneWidget);
    });

    testWidgets('a sharp photo is added without a warning', (tester) async {
      final controller = _controller(FakeProductImageRepository());
      await tester.pumpSection(
        controller,
        capture: _captureReturning(testJpeg),
      );

      await tester.addPhotoWithCamera();

      expect(find.byType(AlertDialog), findsNothing);
      expect(controller.slots, hasLength(1));
    });

    testWidgets('a camera that cannot open suggests the gallery', (
      tester,
    ) async {
      final controller = _controller(FakeProductImageRepository());
      await tester.pumpSection(
        controller,
        capture: ({required bool camera}) async =>
            throw Exception('camera_access_denied'),
      );

      await tester.addPhotoWithCamera();

      expect(
        find.text('Camera not available. Choose from gallery instead.'),
        findsOneWidget,
      );
      expect(controller.slots, isEmpty);
    });

    testWidgets(
      'failed upload shows "not uploaded, retry" and retry succeeds',
      (tester) async {
        final repo = FakeProductImageRepository()
          ..uploadErrors.add(const NetworkUnavailableException());
        final controller = _controller(repo, productId: 'p-1');
        await tester.pumpSection(
          controller,
          capture: _captureReturning(testJpeg),
        );

        await tester.addPhotoWithCamera();

        expect(controller.slots.single.status, PhotoSlotStatus.failed);
        expect(find.text('Not uploaded, retry'), findsOneWidget);

        await tester.tap(find.byKey(retryProductPhotoKey));
        await tester.pumpAndSettle();

        expect(repo.uploads, hasLength(2));
        expect(controller.slots.single.status, PhotoSlotStatus.uploaded);
        expect(find.text('Not uploaded, retry'), findsNothing);
        expect(find.byKey(retryProductPhotoKey), findsNothing);
      },
    );

    testWidgets(
      'delete asks for confirmation before removing an uploaded photo',
      (tester) async {
        final repo = FakeProductImageRepository()..existing = _existing(1);
        final controller = _controller(repo, productId: 'p-1');
        await controller.load();
        await tester.pumpSection(controller);

        await tester.tap(find.byKey(deleteProductPhotoKey));
        await tester.pumpAndSettle();

        expect(find.text('Delete this photo?'), findsOneWidget);
        expect(repo.deletes, isEmpty);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(repo.deletes, isEmpty);
        expect(find.byKey(productPhotoTileKey), findsOneWidget);

        await tester.tap(find.byKey(deleteProductPhotoKey));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(repo.deletes, [('p-1', 'img-x0')]);
        expect(find.byKey(productPhotoTileKey), findsNothing);
      },
    );
  });

  group('Photos in the product form', () {
    late FakeProductImageRepository images;
    late FakeProductRepository products;

    setUp(() {
      images = FakeProductImageRepository();
      products = FakeProductRepository();
    });

    Future<void> openNewProductForm(
      WidgetTester tester, {
      Set<String> permissions = const {'catalog.read', 'catalog.write'},
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(products),
            productImageRepositoryProvider.overrideWithValue(images),
            photoCaptureProvider.overrideWithValue(_captureReturning(testJpeg)),
            productPhotosControllerFactoryProvider.overrideWithValue(
              (productId) => _controller(images, productId: productId),
            ),
            sessionControllerProvider.overrideWith(
              () => _ReadySession(_sessionWith(permissions)),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const ProductFormPage()),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    Future<void> addPhoto(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(addProductPhotoKey));
      await tester.addPhotoWithCamera();
    }

    Future<void> saveBiscuit(WidgetTester tester) async {
      await tester.enterText(find.byKey(productNameKey), 'Biscuit');
      final next = find.widgetWithText(FilledButton, 'Next: Selling options');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(productSellingPriceKey), '10');
      await tester.scrollUntilVisible(
        find.byKey(saveProductKey),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(saveProductKey));
      await tester.pumpAndSettle();
    }

    testWidgets('sits between the identity fields and the stock basis', (
      tester,
    ) async {
      await openNewProductForm(tester);

      final category = tester.getTopLeft(find.byKey(productCategoryKey)).dy;
      final photos = tester.getTopLeft(find.text('Photos')).dy;
      final stockBasis = tester
          .getTopLeft(find.text('How is stock counted?'))
          .dy;
      expect(photos, greaterThan(category));
      expect(photos, lessThan(stockBasis));
    });

    testWidgets('without catalog.write the form offers no Add photo tile', (
      tester,
    ) async {
      await openNewProductForm(tester, permissions: const {'catalog.read'});

      expect(find.text('Photos'), findsOneWidget);
      expect(find.byKey(addProductPhotoKey), findsNothing);
    });

    testWidgets('a pending photo on a new product prompts before discard', (
      tester,
    ) async {
      await openNewProductForm(tester);
      await addPhoto(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsOneWidget);
      expect(images.uploads, isEmpty);
    });

    testWidgets('creating the product uploads its pending photos', (
      tester,
    ) async {
      await openNewProductForm(tester);
      await addPhoto(tester);

      await saveBiscuit(tester);

      expect(products.createdDrafts.single.name, 'Biscuit');
      expect(images.uploads.single.$1, 'biscuit-id');
      expect(find.byKey(postSaveDoneKey), findsOneWidget);
      expect(find.textContaining('Some photos did not upload'), findsNothing);
    });

    testWidgets('a failed photo upload still saves and says so', (
      tester,
    ) async {
      images.uploadErrors.add(const NetworkUnavailableException());
      await openNewProductForm(tester);
      await addPhoto(tester);

      await saveBiscuit(tester);

      expect(products.createdDrafts, hasLength(1));
      expect(find.byKey(postSaveDoneKey), findsOneWidget);
      expect(
        find.text(
          'Product saved. Some photos did not upload; open the product to '
          'retry.',
        ),
        findsOneWidget,
      );
    });
  });
}
