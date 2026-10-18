import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_bill_drawer.dart';
import 'package:unknown/features/billing/presentation/workspace/camera_first_billing_workspace.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

import '../../../support/compact_device.dart';

class _FakeBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  final List<Bill> drafts;
  _FakeBillingRepo(this.drafts);

  @override
  Future<Bill?> getById(String billId) async =>
      drafts.where((b) => b.id == billId).firstOrNull;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async =>
      BillPage(items: drafts, nextCursor: null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProductRepo implements ProductRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSessionController extends SessionController {
  _FakeSessionController(this.session);
  final SessionState session;

  @override
  SessionState build() => session;
}

void main() {
  final testBill = Bill(
    id: 'b-1',
    number: 1,
    status: BillStatus.draft,
    version: 1,
    lines: [
      BillLine(
        id: 'l-1',
        billId: 'b-1',
        productId: 'p-1',
        productName: 'Organic Whole Milk 1L',
        sellingOptionId: 'opt-1',
        sellingOptionLabel: 'bottle',
        sellingOptionKind: SellingOptionKind.fixed,
        productBaseUnit: BaseUnit.piece,
        baseUnitsPerInputUnit: 1,
        baseQuantity: 1,
        unitPricePaise: 6500,
        pricedBaseQuantity: 1,
        lineTotalPaise: 6500,
        createdAt: DateTime.utc(2026, 10, 1),
      ),
    ],
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
  );

  Widget buildApp({
    required List<Bill> drafts,
    bool disableAnimations = false,
  }) {
    return ProviderScope(
      overrides: [
        billingRepositoryProvider.overrideWithValue(_FakeBillingRepo(drafts)),
        productRepositoryProvider.overrideWithValue(_FakeProductRepo()),
        sessionControllerProvider.overrideWith(
          () => _FakeSessionController(
            SessionReady(
              user: UserProfile(
                id: 'u-1',
                firebaseUid: 'fb-1',
                phoneNumber: '+919876543210',
                displayName: 'Cashier',
                isActive: true,
                createdAt: DateTime.now(),
                updatedAt: DateTime.now(),
              ),
              selectedStore: StoreMembershipSummary(
                storeId: 's-1',
                storeName: 'Test Store',
                isOwner: true,
                roles: const {},
                permissions: const {
                  'billing.read',
                  'billing.create',
                  'billing.update',
                  'billing.complete',
                },
                membershipStatus: 'active',
                membershipVersion: 1,
                createdAt: DateTime.now(),
              ),
              allStores: const [],
            ),
          ),
        ),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: child!,
        ),
        home: const Scaffold(body: BillingPage()),
      ),
    );
  }

  testWidgets(
    'fits 360x640 at 200% font scale without overflow and keeps controls reachable',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpCompactDevice(
        tester,
        buildApp(drafts: [testBill]),
        textScale: 2.0,
      );

      // Verify no assertion / overflow errors
      expect(tester.takeException(), isNull);

      // Verify visibility of essential controls
      expect(find.byKey(cameraFirstWorkspaceKey), findsOneWidget);
      expect(find.byKey(billingDrawerHeaderKey), findsOneWidget);
      expect(find.byKey(searchBillingProductKey), findsOneWidget);
      expect(find.byKey(completeBillButtonKey), findsOneWidget);

      // Verify touch targets have at least 48dp dimension
      final searchBox = tester.getRect(find.byKey(searchBillingProductKey));
      expect(searchBox.height, greaterThanOrEqualTo(48.0));

      final payBox = tester.getRect(find.byKey(completeBillButtonKey));
      expect(payBox.height, greaterThanOrEqualTo(48.0));

      final backBox = tester.getRect(find.byKey(billingHeaderBackKey));
      expect(backBox.width, greaterThanOrEqualTo(48.0));
      expect(backBox.height, greaterThanOrEqualTo(48.0));
    },
  );

  testWidgets(
    'drawer header semantics expose single button with expanded state and no nested handle semantics',
    (tester) async {
      await tester.pumpWidget(buildApp(drafts: [testBill]));
      await tester.pumpAndSettle();

      final headerFinder = find.byKey(billingDrawerHeaderKey);
      expect(headerFinder, findsOneWidget);

      final collapsedSemantics = tester.getSemantics(headerFinder);
      expect(collapsedSemantics.flagsCollection.isButton, isTrue);
      expect(
        collapsedSemantics.flagsCollection.isExpanded,
        ui.Tristate.isFalse,
      );
      expect(collapsedSemantics.label, contains('Review Bill 1'));
      expect(collapsedSemantics.label, contains('1 item'));

      // Tap header to expand
      await tester.tap(headerFinder);
      await tester.pumpAndSettle();

      final expandedSemantics = tester.getSemantics(headerFinder);
      expect(expandedSemantics.flagsCollection.isButton, isTrue);
      expect(expandedSemantics.flagsCollection.isExpanded, ui.Tristate.isTrue);
      expect(expandedSemantics.label, contains('Collapse Bill 1'));

      // Verify drag handle does NOT have independent semantic node
      expect(find.bySemanticsLabel('Drag handle'), findsNothing);
    },
  );

  testWidgets(
    'reduced motion (disableAnimations) completes state transition immediately',
    (tester) async {
      await tester.pumpWidget(
        buildApp(drafts: [testBill], disableAnimations: true),
      );
      await tester.pumpAndSettle();

      final headerFinder = find.byKey(billingDrawerHeaderKey);
      expect(find.text('Review bill'), findsOneWidget);

      // Tap header to expand with disableAnimations: true
      await tester.tap(headerFinder);
      await tester.pump();

      // Immediately expanded without waiting for animation timer
      expect(find.text('Back to scanning'), findsOneWidget);

      // Tap to collapse
      await tester.tap(headerFinder);
      await tester.pump();

      // Immediately collapsed
      expect(find.text('Review bill'), findsOneWidget);
    },
  );
}
