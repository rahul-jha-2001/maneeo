import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/barcode_capture_page.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_identity_step.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';
import 'package:unknown/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:unknown/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:unknown/features/scanner/presentation/camera_disclosure_gate.dart';

import '../../../../support/compact_device.dart';

class _MemoryCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  _MemoryCameraDisclosurePreferences({this.acknowledged = false});

  bool acknowledged;

  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => acknowledged;

  @override
  Future<void> markCameraDisclosureAcknowledged() async {
    acknowledged = true;
  }
}

void main() {
  group('ProductIdentityStep', () {
    testWidgets(
      'renders all three stock counting choices with consequence text',
      (tester) async {
        var state = ProductFormState.blank();

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ProductIdentityStep(
                  state: state,
                  isExistingProduct: false,
                  onStateChanged: (s) => state = s,
                  onContinue: () {},
                ),
              ),
            ),
          ),
        );

        expect(find.byKey(productNameKey), findsOneWidget);
        expect(find.byKey(productBarcodeKey), findsOneWidget);
        expect(find.byKey(productBaseUnitKey), findsOneWidget);

        expect(find.text('By item'), findsOneWidget);
        expect(find.text('By weight'), findsOneWidget);
        expect(find.text('By volume'), findsOneWidget);
        expect(find.text('Items count individually'), findsOneWidget);

        // Select weight
        await tester.tap(find.text('By weight'));
        await tester.pumpAndSettle();
        expect(state.baseUnit, BaseUnit.gram);

        // Re-pump with updated state
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ProductIdentityStep(
                  state: state,
                  isExistingProduct: false,
                  onStateChanged: (s) => state = s,
                  onContinue: () {},
                ),
              ),
            ),
          ),
        );
        expect(find.text('Weight stores grams'), findsOneWidget);

        // Select volume
        await tester.tap(find.text('By volume'));
        await tester.pumpAndSettle();
        expect(state.baseUnit, BaseUnit.millilitre);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ProductIdentityStep(
                  state: state,
                  isExistingProduct: false,
                  onStateChanged: (s) => state = s,
                  onContinue: () {},
                ),
              ),
            ),
          ),
        );
        expect(find.text('Volume stores millilitres'), findsOneWidget);
      },
    );

    testWidgets('displays suggestion banner with editable content', (
      tester,
    ) async {
      final suggestion = CatalogSuggestion(
        catalogEntryId: 'cat-123',
        code: '8901234567890',
        suggestedName: 'Sunflower Oil 1L',
        suggestedCategory: 'Oils',
        netContentValue: 1000,
        netContentUnit: BaseUnit.millilitre,
        source: 'brand_database',
        confidence: CatalogConfidence.high,
        lastVerifiedAt: DateTime.utc(2026, 10, 1),
      );

      final state = ProductFormState.blank(suggestion: suggestion);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ProductIdentityStep(
                state: state,
                suggestion: suggestion,
                isExistingProduct: false,
                onStateChanged: (_) {},
                onContinue: () {},
              ),
            ),
          ),
        ),
      );

      expect(
        find.textContaining('Suggested from brand_database · high confidence'),
        findsOneWidget,
      );
      expect(find.textContaining('Verified 2026-10-01'), findsOneWidget);
      expect(find.text('Sunflower Oil 1L'), findsOneWidget);
      expect(find.text('8901234567890'), findsOneWidget);
      expect(find.text('Oils'), findsOneWidget);
      expect(find.text('Volume stores millilitres'), findsOneWidget);
    });

    testWidgets('validates required name before continuing', (tester) async {
      var continued = false;
      final state = ProductFormState.blank();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ProductIdentityStep(
                state: state,
                isExistingProduct: false,
                onStateChanged: (_) {},
                onContinue: () => continued = true,
              ),
            ),
          ),
        ),
      );

      await tester.tap(
        find.widgetWithText(FilledButton, 'Next: Selling options'),
      );
      await tester.pumpAndSettle();

      expect(continued, isFalse);
      expect(find.text('Name is required'), findsOneWidget);
    });

    testWidgets(
      'existing product shows read-only stock basis with exact Why explanation',
      (tester) async {
        final product = Product(
          id: 'prod-existing',
          name: 'Existing Soap',
          costPricePaise: 2000,
          costBasisBaseQuantity: 1,
          defaultSellingPricePaise: 3000,
          baseUnit: BaseUnit.piece,
          stockBaseQuantity: 10,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 2),
          sellingOptions: const [
            SellingOption(
              id: 'opt-soap',
              productId: 'prod-existing',
              label: '1 bar',
              baseUnitsPerInputUnit: 1,
              pricePaise: 3000,
              pricedBaseQuantity: 1,
              sortOrder: 0,
              kind: SellingOptionKind.fixed,
              isActive: true,
            ),
          ],
        );

        final state = ProductFormState.fromProduct(product);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ProductIdentityStep(
                  state: state,
                  isExistingProduct: true,
                  currentStockBaseQuantity: product.stockBaseQuantity,
                  onStateChanged: (_) {},
                  onContinue: () {},
                ),
              ),
            ),
          ),
        );

        expect(find.text('Counted by item · stored in pieces'), findsOneWidget);
        expect(find.text('Current stock: 10 items'), findsOneWidget);
        expect(find.text('Why?'), findsOneWidget);

        await tester.tap(find.text('Why?'));
        await tester.pumpAndSettle();

        expect(find.text('Why is this locked?'), findsOneWidget);
        expect(
          find.text(
            'Previous stock and sales are recorded in this unit. '
            'Changing it would make those quantities incorrect. '
            'Create a new product if the original unit was wrong.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'barcode scan action opens BarcodeCapturePage and populates barcode',
      (tester) async {
        var state = ProductFormState.blank();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cameraDisclosurePreferencesProvider.overrideWithValue(
                _MemoryCameraDisclosurePreferences(acknowledged: true),
              ),
              inventoryScannerBuilderProvider.overrideWithValue(
                (onScan) => ElevatedButton(
                  key: const ValueKey('fake-scan-trigger'),
                  onPressed: () => onScan('8907777888899'),
                  child: const Text('Simulate Scan'),
                ),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: ProductIdentityStep(
                  state: state,
                  isExistingProduct: false,
                  onStateChanged: (s) => state = s,
                  onContinue: () {},
                ),
              ),
            ),
          ),
        );

        // Find scan icon button inside/adjacent to barcode field
        final scanButton = find.byKey(
          const ValueKey('scan-product-barcode-button'),
        );
        expect(scanButton, findsOneWidget);

        // Verify touch target size is at least 48x48
        final buttonSize = tester.getSize(scanButton);
        expect(buttonSize.width, greaterThanOrEqualTo(48.0));
        expect(buttonSize.height, greaterThanOrEqualTo(48.0));

        await tester.tap(scanButton);
        await tester.pumpAndSettle();

        // We should now be on BarcodeCapturePage
        expect(find.byType(BarcodeCapturePage), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('fake-scan-trigger')));
        await tester.pumpAndSettle();

        expect(state.barcode, '8907777888899');
      },
    );

    testWidgets(
      'compact-device verification: 360x640 at 200% text scale and keyboard inset',
      (tester) async {
        final state = ProductFormState.blank();

        await pumpCompactDevice(
          tester,
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ProductIdentityStep(
                    state: state,
                    isExistingProduct: false,
                    onStateChanged: (_) {},
                    onContinue: () {},
                  ),
                ),
              ),
            ),
          ),
          textScale: 2.0,
          keyboardInset: 300.0,
        );

        expect(find.byKey(productNameKey), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Next: Selling options'),
          findsOneWidget,
        );
      },
    );
  });

  group('BarcodeCapturePage camera disclosure', () {
    testWidgets(
      'unacknowledged scan shows the disclosure and does not build the scanner',
      (tester) async {
        final preferences = _MemoryCameraDisclosurePreferences();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cameraDisclosurePreferencesProvider.overrideWithValue(
                preferences,
              ),
            ],
            child: const MaterialApp(home: BarcodeCapturePage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(cameraDisclosureCopy), findsOneWidget);
        // The widget that starts the camera must not exist yet, so the system
        // permission prompt cannot have been triggered.
        expect(find.byType(BarcodeScannerView), findsNothing);
      },
    );

    testWidgets('acknowledged install builds the scanner immediately', (
      tester,
    ) async {
      final preferences = _MemoryCameraDisclosurePreferences(
        acknowledged: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cameraDisclosurePreferencesProvider.overrideWithValue(preferences),
          ],
          child: const MaterialApp(home: BarcodeCapturePage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(BarcodeScannerView), findsOneWidget);
      expect(find.text(cameraDisclosureCopy), findsNothing);
    });
  });
}
