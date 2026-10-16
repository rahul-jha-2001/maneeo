import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_bill_drawer.dart';
import 'package:unknown/features/inventory/domain/product.dart';

void main() {
  final testBill = Bill(
    id: 'b-24',
    number: 24,
    status: BillStatus.draft,
    version: 1,
    lines: [
      BillLine(
        id: 'l-1',
        billId: 'b-24',
        productId: 'p-1',
        productName: 'Item 1',
        sellingOptionId: 'opt-1',
        sellingOptionLabel: 'piece',
        sellingOptionKind: SellingOptionKind.fixed,
        productBaseUnit: BaseUnit.piece,
        baseUnitsPerInputUnit: 1,
        baseQuantity: 1,
        unitPricePaise: 14000,
        pricedBaseQuantity: 1,
        lineTotalPaise: 14000,
        createdAt: DateTime.utc(2026, 10, 1),
      ),
      BillLine(
        id: 'l-2',
        billId: 'b-24',
        productId: 'p-2',
        productName: 'Item 2',
        sellingOptionId: 'opt-2',
        sellingOptionLabel: 'piece',
        sellingOptionKind: SellingOptionKind.fixed,
        productBaseUnit: BaseUnit.piece,
        baseUnitsPerInputUnit: 1,
        baseQuantity: 1,
        unitPricePaise: 14000,
        pricedBaseQuantity: 1,
        lineTotalPaise: 14000,
        createdAt: DateTime.utc(2026, 10, 1),
      ),
      BillLine(
        id: 'l-3',
        billId: 'b-24',
        productId: 'p-3',
        productName: 'Item 3',
        sellingOptionId: 'opt-3',
        sellingOptionLabel: 'piece',
        sellingOptionKind: SellingOptionKind.fixed,
        productBaseUnit: BaseUnit.piece,
        baseUnitsPerInputUnit: 1,
        baseQuantity: 1,
        unitPricePaise: 14000,
        pricedBaseQuantity: 1,
        lineTotalPaise: 14000,
        createdAt: DateTime.utc(2026, 10, 1),
      ),
    ],
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
  );

  testWidgets(
    'collapsed drawer displays Review bill, item count, formatted total, and single semantic header',
    (tester) async {
      var expandRequested = false;
      var collapseRequested = false;
      var collapseCompleted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BillingBillDrawer(
              state: BillingDrawerState.collapsed,
              bill: testBill,
              collapsedConfirmation: const Text('Last added item'),
              expandedCart: const Text('Cart line items'),
              actions: const Text('Actions bar'),
              onExpandRequested: () => expandRequested = true,
              onCollapseRequested: () => collapseRequested = true,
              onCollapseAnimationCompleted: () => collapseCompleted = true,
            ),
          ),
        ),
      );

      expect(find.text('Review bill'), findsOneWidget);
      expect(find.text('3 items · '), findsOneWidget);
      expect(find.text('₹420.00'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(billingDrawerHeaderKey)).label,
        contains('Review Bill 24'),
      );

      // Tap header to request expand
      await tester.tap(find.byKey(billingDrawerHeaderKey));
      expect(expandRequested, isTrue);
      expect(collapseRequested, isFalse);
    },
  );

  testWidgets(
    'expanded drawer displays Back to scanning and tapping requests collapse',
    (tester) async {
      var expandRequested = false;
      var collapseRequested = false;
      var collapseCompleted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BillingBillDrawer(
              state: BillingDrawerState.expanded,
              bill: testBill,
              collapsedConfirmation: const Text('Last added item'),
              expandedCart: const Text('Cart line items'),
              actions: const Text('Actions bar'),
              onExpandRequested: () => expandRequested = true,
              onCollapseRequested: () => collapseRequested = true,
              onCollapseAnimationCompleted: () => collapseCompleted = true,
            ),
          ),
        ),
      );

      expect(find.text('Back to scanning'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(billingDrawerHeaderKey)).label,
        contains('Bill 24'),
      );

      // Tap header to request collapse
      await tester.tap(find.byKey(billingDrawerHeaderKey));
      expect(collapseRequested, isTrue);
      expect(expandRequested, isFalse);
    },
  );

  testWidgets('dragging to intermediate extent snaps to nearest detent', (
    tester,
  ) async {
    var expandRequested = false;
    var collapseRequested = false;
    var collapseCompleted = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BillingBillDrawer(
            state: BillingDrawerState.collapsed,
            bill: testBill,
            collapsedConfirmation: const Text('Last added item'),
            expandedCart: const Text('Cart line items'),
            actions: const Text('Actions bar'),
            onExpandRequested: () => expandRequested = true,
            onCollapseRequested: () => collapseRequested = true,
            onCollapseAnimationCompleted: () => collapseCompleted = true,
          ),
        ),
      ),
    );

    // Drag upward slightly
    await tester.drag(
      find.byKey(billingDrawerHeaderKey),
      const Offset(0, -100),
    );
    await tester.pumpAndSettle();

    // Drawer should have fired onExpandRequested
    expect(expandRequested, isTrue);
  });

  testWidgets(
    'when cart has positive scroll offset, downward drag scrolls cart rather than collapsing',
    (tester) async {
      var collapseRequested = false;
      final scrollController = ScrollController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BillingBillDrawer(
              state: BillingDrawerState.expanded,
              bill: testBill,
              collapsedConfirmation: const Text('Last added item'),
              expandedCart: ListView.builder(
                controller: scrollController,
                itemCount: 50,
                itemBuilder: (context, index) =>
                    ListTile(title: Text('Cart item #$index')),
              ),
              actions: const Text('Actions bar'),
              onExpandRequested: () {},
              onCollapseRequested: () => collapseRequested = true,
              onCollapseAnimationCompleted: () {},
            ),
          ),
        ),
      );

      // Scroll cart list down first
      scrollController.jumpTo(200);
      await tester.pump();
      expect(scrollController.offset, 200);

      // Drag downward inside cart
      await tester.drag(find.text('Cart item #10'), const Offset(0, 100));
      await tester.pump();

      // Cart offset reduced, but collapse was not requested
      expect(scrollController.offset, lessThan(200));
      expect(collapseRequested, isFalse);
    },
  );
}
