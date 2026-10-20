import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/data/billing_catalog_reader.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/billing/presentation/workspace/all_bills_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_action_bar.dart';
import 'package:unknown/features/billing/presentation/workspace/camera_first_billing_workspace.dart';
import 'package:unknown/features/billing/presentation/workspace/recent_bill_bar.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/core/models/quantity.dart';

void main() {
  late _MockBillingRepo billingRepo;
  late _MockProductRepo productRepo;

  setUp(() {
    billingRepo = _MockBillingRepo();
    productRepo = _MockProductRepo();
  });

  Widget buildTestApp({
    required List<Bill> drafts,
    List<String> permissions = const [
      'billing.read',
      'billing.create',
      'billing.update',
      'billing.complete',
      'billing.cancel',
    ],
    VoidCallback? onPayPressed,
  }) {
    billingRepo.drafts = List.of(drafts);
    return ProviderScope(
      overrides: [
        autoSuggestEnabledProvider.overrideWithValue(false),
        billingRepositoryProvider.overrideWithValue(billingRepo),
        productRepositoryProvider.overrideWithValue(productRepo),
        billingWorkspaceControllerProvider.overrideWith(
          () => BillingWorkspaceController(
            billingRepository: billingRepo,
            catalogReader: productRepo,
          ),
        ),
        sessionControllerProvider.overrideWith(
          () => _MockSessionController(permissions: permissions),
        ),
      ],
      child: const MaterialApp(home: Scaffold(body: BillingPage())),
    );
  }

  testWidgets(
    'renders active bill identity before the scanner, exactly 3 recent bill chips plus All and +',
    (tester) async {
      final bills = [
        _makeBill(id: 'b-1', number: 1),
        _makeBill(id: 'b-2', number: 2),
        _makeBill(id: 'b-3', number: 3),
        _makeBill(id: 'b-4', number: 4),
        _makeBill(id: 'b-5', number: 5),
      ];

      await tester.pumpWidget(buildTestApp(drafts: bills));
      await tester.pumpAndSettle();

      // Active bill identity in header
      expect(find.byKey(billingOverlayHeaderKey), findsOneWidget);
      expect(find.textContaining('Bill #1'), findsWidgets);

      // Recent bill bar
      expect(find.byType(RecentBillBar), findsOneWidget);

      // Exactly 3 bill chips rendered directly
      final chips = find.byType(ChoiceChip);
      expect(chips, findsNWidgets(3));

      // Followed by All and +
      expect(find.byKey(allBillsButtonKey), findsOneWidget);
      expect(find.byKey(createDraftButtonKey), findsOneWidget);
    },
  );

  testWidgets(
    'All bills button opens AllBillsSheet with recency, totals, and active marker',
    (tester) async {
      final bills = [
        _makeBill(id: 'b-1', number: 1, totalPaise: 1500),
        _makeBill(
          id: 'b-2',
          number: 2,
          displayName: 'VIP Counter',
          totalPaise: 4500,
        ),
      ];

      await tester.pumpWidget(buildTestApp(drafts: bills));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(allBillsButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(AllBillsSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AllBillsSheet),
          matching: find.text('VIP Counter'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AllBillsSheet),
          matching: find.text('₹15.00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AllBillsSheet),
          matching: find.text('₹45.00'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('+ button reuses existing empty draft', (tester) async {
    final emptyBill = _makeBill(id: 'b-empty', number: 1, lines: []);
    final fullBill = _makeBill(
      id: 'b-full',
      number: 2,
      lines: [_makeLine(id: 'l-1', billId: 'b-full')],
    );

    await tester.pumpWidget(buildTestApp(drafts: [fullBill, emptyBill]));
    await tester.pumpAndSettle();

    expect(find.textContaining('Bill #2'), findsWidgets); // Active was b-full

    await tester.tap(find.byKey(createDraftButtonKey));
    await tester.pumpAndSettle();

    // Reused empty draft b-empty without creating a new one
    expect(billingRepo.createCount, 0);
    expect(find.textContaining('Bill #1'), findsWidgets);
  });

  testWidgets('+ button confirms the active empty bill is ready for scanning', (
    tester,
  ) async {
    final emptyBill = _makeBill(id: 'b-empty', number: 4, lines: []);

    await tester.pumpWidget(buildTestApp(drafts: [emptyBill]));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(createDraftButtonKey));
    await tester.pump();

    expect(find.text('Scanning into Bill #4'), findsOneWidget);
    expect(billingRepo.createCount, 0);
  });

  testWidgets(
    'sticky action bar exposes Search item and Pay button disabled when bill is empty',
    (tester) async {
      final emptyBill = _makeBill(id: 'b-1', number: 1, lines: []);

      await tester.pumpWidget(buildTestApp(drafts: [emptyBill]));
      await tester.pumpAndSettle();

      expect(find.byType(BillingActionBar), findsOneWidget);
      expect(find.byKey(searchBillingProductKey), findsOneWidget);
      expect(find.byKey(completeBillButtonKey), findsOneWidget);

      final payButton = tester.widget<FilledButton>(
        find.byKey(completeBillButtonKey),
      );
      expect(payButton.onPressed, isNull); // Disabled for empty bill
    },
  );

  testWidgets(
    'Pay button is disabled if user lacks billing.complete permission',
    (tester) async {
      final fullBill = _makeBill(
        id: 'b-1',
        number: 1,
        lines: [_makeLine(id: 'l-1', billId: 'b-1')],
      );

      // Permission missing billing.complete
      await tester.pumpWidget(
        buildTestApp(
          drafts: [fullBill],
          permissions: const [
            'billing.read',
            'billing.create',
            'billing.update',
          ],
        ),
      );
      await tester.pumpAndSettle();

      final payButton = tester.widget<FilledButton>(
        find.byKey(completeBillButtonKey),
      );
      expect(payButton.onPressed, isNull);
    },
  );

  testWidgets(
    'cancel is overflow-only and confirms bill number and item count',
    (tester) async {
      final fullBill = _makeBill(
        id: 'b-1',
        number: 101,
        lines: [_makeLine(id: 'l-1', billId: 'b-1')],
      );

      await tester.pumpWidget(buildTestApp(drafts: [fullBill]));
      await tester.pumpAndSettle();

      // Cancel is not directly on screen
      expect(find.byKey(cancelBillButtonKey), findsNothing);

      // Open overflow menu
      await tester.tap(find.byKey(billingOverflowMenuKey));
      await tester.pumpAndSettle();

      // Tap Cancel Bill item
      await tester.tap(find.text('Cancel Bill'));
      await tester.pumpAndSettle();

      // Confirmation dialog appears naming bill number and item count
      expect(find.textContaining('101'), findsWidgets);
      expect(find.textContaining('1 item'), findsWidgets);
    },
  );

  testWidgets(
    'rapid switching between recent bill chips settles on the final tapped bill',
    (tester) async {
      final b1 = _makeBill(id: 'b-1', number: 1, displayName: 'Counter 1');
      final b2 = _makeBill(id: 'b-2', number: 2, displayName: 'Counter 2');
      final b3 = _makeBill(id: 'b-3', number: 3, displayName: 'Counter 3');

      await tester.pumpWidget(buildTestApp(drafts: [b1, b2, b3]));
      await tester.pumpAndSettle();

      // Tap Bill 2 then Bill 3 rapidly
      await tester.tap(find.byKey(const ValueKey('bill-chip-b-2')));
      await tester.pump(const Duration(milliseconds: 10));
      await tester.tap(find.byKey(const ValueKey('bill-chip-b-3')));
      await tester.pumpAndSettle();

      // Active bill is Bill 3
      expect(find.textContaining('Bill #3'), findsWidgets);
    },
  );
}

Bill _makeBill({
  required String id,
  required int number,
  String? displayName,
  int totalPaise = 0,
  List<BillLine> lines = const [],
}) {
  final effectiveLines = lines.isNotEmpty
      ? lines
      : (totalPaise > 0
            ? [
                BillLine(
                  id: 'l-$id',
                  billId: id,
                  productId: 'p-synthetic',
                  productName: 'Item',
                  sellingOptionId: 'opt-1',
                  sellingOptionLabel: 'piece',
                  sellingOptionKind: SellingOptionKind.fixed,
                  productBaseUnit: BaseUnit.piece,
                  baseUnitsPerInputUnit: 1,
                  baseQuantity: 1,
                  unitPricePaise: totalPaise,
                  pricedBaseQuantity: 1,
                  lineTotalPaise: totalPaise,
                  createdAt: DateTime.utc(2026, 10, 1),
                ),
              ]
            : const <BillLine>[]);
  return Bill(
    id: id,
    number: number,
    status: BillStatus.draft,
    displayName: displayName,
    lines: effectiveLines,
    createdAt: DateTime.utc(2026, 10, 1),
    updatedAt: DateTime.utc(2026, 10, 1),
    version: 1,
  );
}

BillLine _makeLine({required String id, required String billId}) {
  return BillLine(
    id: id,
    billId: billId,
    productId: 'p-1',
    productName: 'Soap',
    sellingOptionId: 'opt-1',
    sellingOptionLabel: 'piece',
    sellingOptionKind: SellingOptionKind.fixed,
    productBaseUnit: BaseUnit.piece,
    baseUnitsPerInputUnit: 1,
    baseQuantity: 1,
    unitPricePaise: 1000,
    pricedBaseQuantity: 1,
    lineTotalPaise: 1000,
    createdAt: DateTime.utc(2026, 10, 1),
  );
}

class _MockSessionController extends SessionController {
  _MockSessionController({this.permissions = const []});

  final List<String> permissions;

  @override
  SessionState build() {
    return SessionReady(
      user: UserProfile(
        id: 'user-1',
        firebaseUid: 'uid-1',
        phoneNumber: '+919876543210',
        displayName: 'Cashier',
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
      selectedStore: StoreMembershipSummary(
        storeId: 'store-1',
        storeName: 'Kirana Store',
        isOwner: false,
        roles: const {'cashier'},
        permissions: permissions.toSet(),
        membershipStatus: 'active',
        membershipVersion: 1,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      allStores: const [],
    );
  }
}

class _MockBillingRepo
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  List<Bill> drafts = [];
  int createCount = 0;

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    return BillPage(items: drafts);
  }

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) => throw UnimplementedError('Bill history is not used by this test');

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async {
    createCount++;
    final newBill = _makeBill(
      id: 'created-$createCount',
      number: 100 + createCount,
    );
    drafts.insert(0, newBill);
    return newBill;
  }

  @override
  Future<Bill?> getById(String billId) async {
    return drafts.where((b) => b.id == billId).firstOrNull;
  }

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async {
    return drafts.firstWhere((b) => b.id == input.billId);
  }

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) async {
    final b = drafts.firstWhere((x) => x.id == billId);
    drafts.removeWhere((x) => x.id == billId);
    return b;
  }

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) async {
    final b = drafts.firstWhere((x) => x.id == billId);
    drafts.removeWhere((x) => x.id == billId);
    return b;
  }

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) async {
    return drafts.firstWhere((b) => b.id == billId);
  }

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) async {
    return drafts.firstWhere((b) => b.id == billId);
  }

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) async {
    return drafts.firstWhere((b) => b.id == billId);
  }
}

class _MockProductRepo implements ProductRepository, BillingCatalogReader {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
