import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/camera_first_billing_workspace.dart';
import 'package:unknown/features/inventory/domain/product.dart';

void main() {
  testWidgets(
    'all five workspace regions coexist in one Stack with camera first',
    (tester) async {
      final bill1 = Bill(
        id: 'b-1',
        number: 1,
        status: BillStatus.draft,
        version: 1,
        lines: const [],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );

      var backTapped = false;
      var torchTapped = false;
      var menuTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CameraFirstBillingWorkspace(
              scanner: const SizedBox(key: ValueKey('scanner-widget')),
              activeBill: bill1,
              scannerStatus: ScannerStatus.ready,
              drawerState: BillingDrawerState.collapsed,
              drawer: const SizedBox(key: ValueKey('drawer-widget')),
              recentBills: const SizedBox(key: ValueKey('recent-bills-widget')),
              onBack: () => backTapped = true,
              onToggleTorch: () => torchTapped = true,
              onOpenMenu: () => menuTapped = true,
            ),
          ),
        ),
      );

      // Verify all 5 keys exist
      expect(find.byKey(billingCameraLayerKey), findsOneWidget);
      expect(find.byKey(billingOverlayHeaderKey), findsOneWidget);
      expect(find.byKey(billingScanGuideKey), findsOneWidget);
      expect(find.byKey(billingRecentBillsRailKey), findsOneWidget);
      expect(find.byKey(billingDrawerKey), findsOneWidget);

      // Verify stack hierarchy: camera is first child in Stack
      final stackFinder = find.byType(Stack).first;
      final stack = tester.widget<Stack>(stackFinder);
      expect(stack.children.first.key, billingCameraLayerKey);

      // Verify rebuilding with updated bill rebuilds drawer without replacing camera subtree
      final cameraElementBefore = tester.element(
        find.byKey(billingCameraLayerKey),
      );

      final bill2 = bill1.copyWith(
        lines: [
          BillLine(
            id: 'l-1',
            billId: 'b-1',
            productId: 'p-1',
            productName: 'Soap',
            sellingOptionId: 'opt-1',
            sellingOptionLabel: 'piece',
            baseUnitsPerInputUnit: 1,
            baseQuantity: 1,
            unitPricePaise: 5000,
            pricedBaseQuantity: 1,
            lineTotalPaise: 5000,
            createdAt: DateTime.utc(2026, 10, 1),
            sellingOptionKind: SellingOptionKind.fixed,
            productBaseUnit: BaseUnit.piece,
          ),
        ],
        version: 2,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CameraFirstBillingWorkspace(
              scanner: const SizedBox(key: ValueKey('scanner-widget')),
              activeBill: bill2,
              scannerStatus: ScannerStatus.ready,
              drawerState: BillingDrawerState.collapsed,
              drawer: const SizedBox(key: ValueKey('drawer-widget-updated')),
              recentBills: const SizedBox(key: ValueKey('recent-bills-widget')),
              onBack: () => backTapped = true,
              onToggleTorch: () => torchTapped = true,
              onOpenMenu: () => menuTapped = true,
            ),
          ),
        ),
      );

      final cameraElementAfter = tester.element(
        find.byKey(billingCameraLayerKey),
      );
      expect(identical(cameraElementBefore, cameraElementAfter), isTrue);

      // Verify header callbacks
      await tester.tap(find.byTooltip('Back'));
      expect(backTapped, isTrue);

      await tester.tap(find.byTooltip('Turn on flash'));
      expect(torchTapped, isTrue);

      await tester.tap(find.byTooltip('More options'));
      expect(menuTapped, isTrue);
    },
  );

  testWidgets(
    'billing header is a floating compact bar with bill and status inline',
    (tester) async {
      final bill = Bill(
        id: 'b-header',
        number: 24,
        status: BillStatus.draft,
        version: 1,
        lines: const [],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CameraFirstBillingWorkspace(
              scanner: const SizedBox(),
              activeBill: bill,
              scannerStatus: ScannerStatus.ready,
              drawerState: BillingDrawerState.collapsed,
              drawer: const SizedBox(),
              recentBills: const SizedBox(),
              onBack: () {},
              onToggleTorch: () {},
              onOpenMenu: () {},
            ),
          ),
        ),
      );

      final headerRect = tester.getRect(find.byKey(billingHeaderSurfaceKey));
      final viewportWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(headerRect.left, greaterThanOrEqualTo(12));
      expect(headerRect.right, lessThanOrEqualTo(viewportWidth - 12));
      expect(headerRect.height, inInclusiveRange(64, 80));

      final billCenter = tester.getCenter(find.text('Bill #24'));
      final statusCenter = tester.getCenter(find.text('Scanner ready'));
      expect((billCenter.dy - statusCenter.dy).abs(), lessThan(4));
    },
  );

  testWidgets('scan guide does not draw a second scanner frame', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bill = Bill(
      id: 'b-guide',
      number: 24,
      status: BillStatus.draft,
      version: 1,
      lines: const [],
      createdAt: DateTime.utc(2026, 10, 1),
      updatedAt: DateTime.utc(2026, 10, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CameraFirstBillingWorkspace(
            scanner: const SizedBox(),
            activeBill: bill,
            scannerStatus: ScannerStatus.ready,
            drawerState: BillingDrawerState.collapsed,
            drawer: const SizedBox(),
            recentBills: const SizedBox(),
            onBack: () {},
            onToggleTorch: () {},
            onOpenMenu: () {},
          ),
        ),
      ),
    );

    final guideContainers = tester.widgetList<Container>(
      find.descendant(
        of: find.byKey(billingScanGuideKey),
        matching: find.byType(Container),
      ),
    );
    final outlinedContainers = guideContainers.where((container) {
      final decoration = container.decoration;
      return decoration is BoxDecoration && decoration.border != null;
    });

    expect(outlinedContainers, isEmpty);
  });

  testWidgets(
    'displays confirmation headline and subline when confirmation is active',
    (tester) async {
      final bill = Bill(
        id: 'b-1',
        number: 1,
        status: BillStatus.draft,
        version: 1,
        lines: const [],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CameraFirstBillingWorkspace(
              scanner: const SizedBox(),
              activeBill: bill,
              scannerStatus: ScannerStatus.added,
              drawerState: BillingDrawerState.collapsed,
              confirmation: const ScanConfirmation(
                headline: 'Added 1 × Parle-G',
                subline: 'Bill #1 · ₹10',
              ),
              drawer: const SizedBox(),
              recentBills: const SizedBox(),
              onBack: () {},
              onToggleTorch: () {},
              onOpenMenu: () {},
            ),
          ),
        ),
      );

      expect(find.text('Added 1 × Parle-G'), findsOneWidget);
      expect(find.text('Bill #1 · ₹10'), findsOneWidget);
    },
  );

  testWidgets(
    'shows paused status in header and hides scan guide when drawer is expanded',
    (tester) async {
      final bill = Bill(
        id: 'b-1',
        number: 1,
        status: BillStatus.draft,
        version: 1,
        lines: const [],
        createdAt: DateTime.utc(2026, 10, 1),
        updatedAt: DateTime.utc(2026, 10, 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CameraFirstBillingWorkspace(
              scanner: const SizedBox(),
              activeBill: bill,
              scannerStatus: ScannerStatus.paused,
              drawerState: BillingDrawerState.expanded,
              drawer: const SizedBox(),
              recentBills: const SizedBox(),
              onBack: () {},
              onToggleTorch: () {},
              onOpenMenu: () {},
            ),
          ),
        ),
      );

      expect(find.text('Scanner paused · Review mode'), findsOneWidget);
      // Scan guide reticle is not rendered in expanded review state
      expect(find.byKey(scannerStatusBadgeKey), findsNothing);
    },
  );
}
