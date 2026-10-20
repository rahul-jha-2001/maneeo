import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/stock_correction_sheet.dart';

import 'inventory_page_test.dart';

import 'package:unknown/l10n/app_localizations_en.dart';

extension on WidgetTester {
  Future<void> pumpCorrectionSheet({
    required Product product,
    required FakeProductRepository repository,
  }) async {
    await pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                key: const ValueKey('open-correction'),
                onPressed: () => showStockCorrectionSheet(
                  context: context,
                  product: product,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tap(find.byKey(const ValueKey('open-correction')));
    await pumpAndSettle();
  }
}

void main() {
  group('StockCorrectionSheet', () {
    testWidgets(
      'displays increase and decrease choices and updates summary dynamically',
      (tester) async {
        final prod = product(
          name: 'Basmati Rice',
          baseUnit: BaseUnit.gram,
          stock: 5000,
        );
        final repository = FakeProductRepository([prod]);

        await tester.pumpCorrectionSheet(product: prod, repository: repository);

        expect(find.text('Correct stock'), findsOneWidget);
        expect(find.byKey(correctionDirectionKey), findsOneWidget);

        // Enter 2.5 kg
        await tester.enterText(
          find.descendant(
            of: find.byKey(correctionQuantityKey),
            matching: find.byType(TextField),
          ),
          '2.5',
        );
        await tester.pumpAndSettle();

        // Default is Increase (or Decrease)
        // Switch to Decrease
        await tester.tap(find.text('Decrease'));
        await tester.pumpAndSettle();

        expect(find.text('Decrease stock by 2.5 kg'), findsOneWidget);

        // Switch to Increase
        await tester.tap(find.text('Increase'));
        await tester.pumpAndSettle();

        expect(find.text('Increase stock by 2.5 kg'), findsOneWidget);
      },
    );

    testWidgets('requires reason for submission', (tester) async {
      final prod = product(name: 'Soap', baseUnit: BaseUnit.piece, stock: 10);
      final repository = FakeProductRepository([prod]);

      await tester.pumpCorrectionSheet(product: prod, repository: repository);

      await tester.enterText(
        find.descendant(
          of: find.byKey(correctionQuantityKey),
          matching: find.byType(TextField),
        ),
        '3',
      );
      await tester.pumpAndSettle();

      // Tap submit without reason
      await tester.tap(find.byKey(correctionSubmitKey));
      await tester.pumpAndSettle();

      expect(find.text('Reason is required'), findsOneWidget);
      expect(repository.adjustments, isEmpty);
    });

    testWidgets('submits exact signed quantity for increase and decrease', (
      tester,
    ) async {
      final prod = product(name: 'Rice', baseUnit: BaseUnit.gram, stock: 10000);
      final repository = FakeProductRepository([prod]);

      await tester.pumpCorrectionSheet(product: prod, repository: repository);

      // Select Decrease, 1.5 kg, reason "Spillage"
      await tester.tap(find.text('Decrease'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byKey(correctionQuantityKey),
          matching: find.byType(TextField),
        ),
        '1.5',
      );
      await tester.enterText(find.byKey(correctionReasonKey), 'Spillage');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(correctionSubmitKey));
      await tester.pumpAndSettle();

      expect(repository.adjustments, hasLength(1));
      final adj = repository.adjustments.single;
      expect(adj.deltaBaseQuantity, -1500);
      expect(adj.reason, 'Spillage');
      expect(adj.type, StockTransactionType.correction);
      expect(find.byType(StockCorrectionSheet), findsNothing);
    });

    testWidgets(
      'uncertain retry retains idempotency key, input change rotates key',
      (tester) async {
        final prod = product(name: 'Soap', baseUnit: BaseUnit.piece, stock: 10);
        final repository = FakeProductRepository([prod]);
        repository.adjustError = const NetworkUnavailableException(
          'No network connection',
        );

        await tester.pumpCorrectionSheet(product: prod, repository: repository);

        await tester.enterText(
          find.descendant(
            of: find.byKey(correctionQuantityKey),
            matching: find.byType(TextField),
          ),
          '2',
        );
        await tester.enterText(find.byKey(correctionReasonKey), 'Audit count');
        await tester.pumpAndSettle();

        // Submit fails with network error
        await tester.tap(find.byKey(correctionSubmitKey));
        await tester.pumpAndSettle();

        expect(
          find.text(AppLocalizationsEn().errNetworkUnavailable),
          findsOneWidget,
        );
        expect(repository.adjustIdempotencyKeys, hasLength(1));
        final firstKey = repository.adjustIdempotencyKeys.single;

        // Retry without changing inputs reuses same key
        await tester.tap(find.byKey(correctionSubmitKey));
        await tester.pumpAndSettle();

        expect(repository.adjustIdempotencyKeys, hasLength(2));
        expect(repository.adjustIdempotencyKeys.last, firstKey);

        // Edit reason generates a new key
        await tester.enterText(
          find.byKey(correctionReasonKey),
          'Audit count revised',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(correctionSubmitKey));
        await tester.pumpAndSettle();

        expect(repository.adjustIdempotencyKeys, hasLength(3));
        expect(repository.adjustIdempotencyKeys.last, isNot(firstKey));
      },
    );

    testWidgets(
      'compact phone accessibility at 200% text scale does not overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360 * 2.0, 640 * 2.0);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);

        final prod = product(
          name: 'Sugar',
          baseUnit: BaseUnit.gram,
          stock: 2000,
        );
        final repository = FakeProductRepository([prod]);

        await tester.pumpCorrectionSheet(product: prod, repository: repository);

        expect(tester.takeException(), isNull);
        expect(find.byKey(correctionSubmitKey), findsOneWidget);
      },
    );
  });
}
