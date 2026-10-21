import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/stock_ledger_sheet.dart';

import 'inventory_page_test.dart';

extension on WidgetTester {
  Future<void> pumpLedgerSheet({
    required Product product,
    required FakeProductRepository repository,
  }) async {
    await pumpWidget(
      ProviderScope(
        overrides: [productRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          home: Scaffold(body: StockLedgerSheet(product: product)),
        ),
      ),
    );
    await pumpAndSettle();
  }
}

void main() {
  group('StockLedgerSheet receipt-aware rendering', () {
    testWidgets(
      'renders pack receipt snapshot with label, count, and total cost',
      (tester) async {
        final prod = product(
          name: 'Basmati Rice',
          baseUnit: BaseUnit.gram,
          stock: 50000,
        );
        final tx = StockTransaction(
          id: 'tx-1',
          productId: prod.id,
          deltaBaseQuantity: 50000,
          type: StockTransactionType.addition,
          createdAt: DateTime.utc(2026, 10, 10, 10, 0),
          receiptKind: StockReceiptKind.pack,
          receiptSellingOptionId: 'deleted-pack-id',
          receiptInputQuantity: '2',
          receiptUnitLabel: '25 kg sack',
          receiptUnitBaseQuantity: 25000,
          receiptTotalCostPaise: 210000,
          receiptSellingPricePaise: 230000,
          receiptSellingPriceBasisBaseQuantity: 25000,
          receiptPrimarySellingOptionId: 'primary-option-at-receipt',
        );
        final repository = FakeProductRepository(
          [prod],
          {
            prod.id: [tx],
          },
        );

        await tester.pumpLedgerSheet(product: prod, repository: repository);

        expect(find.text('2 × 25 kg sack'), findsOneWidget);
        expect(find.textContaining('₹2,100.00'), findsOneWidget);
        expect(find.text('Selling price: ₹2,300.00 for 25 kg'), findsOneWidget);
      },
    );

    testWidgets(
      'renders custom receipt snapshot with input quantity, unit, and total cost',
      (tester) async {
        final prod = product(
          name: 'Loose Wheat',
          baseUnit: BaseUnit.gram,
          stock: 7500,
        );
        final tx = StockTransaction(
          id: 'tx-2',
          productId: prod.id,
          deltaBaseQuantity: 7500,
          type: StockTransactionType.addition,
          createdAt: DateTime.utc(2026, 10, 11, 14, 30),
          receiptKind: StockReceiptKind.custom,
          receiptInputQuantity: '7.5',
          receiptInputUnit: ReceiptInputUnit.kilogram,
          receiptTotalCostPaise: 31500,
        );
        final repository = FakeProductRepository(
          [prod],
          {
            prod.id: [tx],
          },
        );

        await tester.pumpLedgerSheet(product: prod, repository: repository);

        expect(find.textContaining('7.5 kg'), findsOneWidget);
        expect(find.textContaining('₹315.00'), findsOneWidget);
      },
    );

    testWidgets('renders custom receipt without cost when totalCost is null', (
      tester,
    ) async {
      final prod = product(
        name: 'Loose Sugar',
        baseUnit: BaseUnit.gram,
        stock: 5000,
      );
      final tx = StockTransaction(
        id: 'tx-3',
        productId: prod.id,
        deltaBaseQuantity: 5000,
        type: StockTransactionType.addition,
        createdAt: DateTime.utc(2026, 10, 11, 12, 0),
        receiptKind: StockReceiptKind.custom,
        receiptInputQuantity: '5',
        receiptInputUnit: ReceiptInputUnit.kilogram,
        receiptTotalCostPaise: null,
      );
      final repository = FakeProductRepository(
        [prod],
        {
          prod.id: [tx],
        },
      );

      await tester.pumpLedgerSheet(product: prod, repository: repository);

      expect(find.textContaining('5 kg'), findsOneWidget);
      expect(find.textContaining('₹'), findsNothing);
    });

    testWidgets('renders correction with signed amount and required reason', (
      tester,
    ) async {
      final prod = product(name: 'Rice', baseUnit: BaseUnit.gram, stock: 7500);
      final tx = StockTransaction(
        id: 'tx-4',
        productId: prod.id,
        deltaBaseQuantity: -2500,
        type: StockTransactionType.correction,
        reason: 'Damaged packaging during rain',
        createdAt: DateTime.utc(2026, 10, 12, 9, 15),
      );
      final repository = FakeProductRepository(
        [prod],
        {
          prod.id: [tx],
        },
      );

      await tester.pumpLedgerSheet(product: prod, repository: repository);

      expect(find.textContaining('-2.5 kg'), findsOneWidget);
      expect(find.text('Damaged packaging during rain'), findsOneWidget);
      expect(find.text('correction'), findsOneWidget);
    });

    testWidgets(
      'renders legacy addition with signed normalized quantity when receiptKind is null',
      (tester) async {
        final prod = product(
          name: 'Sugar',
          baseUnit: BaseUnit.gram,
          stock: 10000,
        );
        final tx = StockTransaction(
          id: 'tx-legacy',
          productId: prod.id,
          deltaBaseQuantity: 10000,
          type: StockTransactionType.addition,
          createdAt: DateTime.utc(2026, 9, 20, 10, 0),
          receiptKind: null,
        );
        final repository = FakeProductRepository(
          [prod],
          {
            prod.id: [tx],
          },
        );

        await tester.pumpLedgerSheet(product: prod, repository: repository);

        expect(find.textContaining('+10 kg'), findsOneWidget);
      },
    );

    testWidgets('renders empty state when no transactions exist', (
      tester,
    ) async {
      final prod = product(name: 'Shampoo', baseUnit: BaseUnit.piece, stock: 0);
      final repository = FakeProductRepository([prod], {prod.id: []});

      await tester.pumpLedgerSheet(product: prod, repository: repository);

      expect(find.text('No stock movements recorded yet'), findsOneWidget);
    });
  });
}
