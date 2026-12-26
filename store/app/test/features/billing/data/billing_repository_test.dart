import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/database/app_database.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/data/payment_profile_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/checkout.dart';
import 'package:maneeo/features/inventory/data/product_repository.dart';
import 'package:maneeo/features/inventory/domain/product.dart';

void main() {
  late AppDatabase database;
  late DriftProductRepository products;
  late DriftBillingRepository bills;
  late DriftPaymentProfileRepository paymentProfiles;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    products = DriftProductRepository(database);
    bills = DriftBillingRepository(database);
    paymentProfiles = DriftPaymentProfileRepository(database);
  });

  tearDown(() => database.close());

  test('creates multiple numbered draft bills with version 1 and null display name', () async {
    final first = await bills.createDraft(idempotencyKey: 'idemp-1');
    final second = await bills.createDraft(idempotencyKey: 'idemp-2');
    final page = await bills.listDrafts();

    expect(first.number, 1);
    expect(first.version, 1);
    expect(first.displayName, isNull);
    expect(second.number, 2);
    expect(page.items.map((bill) => bill.id), [second.id, first.id]);
    expect(page.items.every((bill) => bill.status == BillStatus.draft), isTrue);
  });

  test('renames draft bill and increments version', () async {
    final draft = await bills.createDraft(idempotencyKey: 'idemp-1');
    expect(draft.version, 1);

    final renamed = await bills.renameDraft(
      billId: draft.id,
      billVersion: draft.version,
      displayName: ' Counter 2 ',
      idempotencyKey: 'idemp-rename',
    );

    expect(renamed.displayName, 'Counter 2');
    expect(renamed.version, 2);

    // Conflict on old version
    expect(
      () => bills.renameDraft(
        billId: draft.id,
        billVersion: 1,
        displayName: 'Counter 3',
        idempotencyKey: 'idemp-conflict',
      ),
      throwsA(isA<VersionConflictException>()),
    );
  });

  test(
    'adds whole and loose lines with exact totals and increments version',
    () async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final rice = await products.createProduct(riceDraft(stock: 10000));
      final draft = await bills.createDraft(idempotencyKey: 'idemp-1');

      final withSoap = await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 1,
        ),
        billVersion: draft.version,
        idempotencyKey: 'idemp-line-1',
      );

      expect(withSoap.version, 2);

      final withRice = await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: rice,
          sellingOption: rice.sellingOptions.single,
          baseQuantity: 500,
        ),
        billVersion: withSoap.version,
        idempotencyKey: 'idemp-line-2',
      );

      expect(withRice.version, 3);
      expect(withRice.lines, hasLength(2));
      expect(withRice.lines.map((line) => line.lineTotalPaise), [1000, 2650]);
      expect(withRice.totalPaise, 3650);
    },
  );

  test('merges repeated compatible lines and increments version', () async {
    final rice = await products.createProduct(riceDraft(stock: 10000));
    final draft = await bills.createDraft(idempotencyKey: 'idemp-1');

    final first = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: rice.sellingOptions.single,
        baseQuantity: 500,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-1',
    );

    final updated = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: rice.sellingOptions.single,
        baseQuantity: 500,
      ),
      billVersion: first.version,
      idempotencyKey: 'idemp-2',
    );

    expect(updated.lines, hasLength(1));
    expect(updated.lines.single.baseQuantity, 1000);
    expect(updated.lines.single.lineTotalPaise, 5300);
    expect(updated.version, 3);
  });

  test('Cash checkout writes one settlement and deducts stock once', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft(idempotencyKey: 'idemp-create');

    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-line',
    );

    final completed = await bills.checkout(
      billId: draft.id,
      billVersion: withLine.version,
      request: const CashCheckoutRequest(
        amountTenderedPaise: 2500,
        customer: CustomerInput(
          phoneNumber: '9876543210',
          displayName: 'Ramesh',
        ),
      ),
      idempotencyKey: 'idemp-checkout',
    );

    expect(completed.status, BillStatus.completed);
    expect(completed.version, withLine.version + 1);
    expect(completed.completedAt, isNotNull);
    expect(completed.settlement, isNotNull);

    final settlement = completed.settlement!;
    expect(settlement.method, SettlementMethod.cash);
    expect(settlement.status, SettlementStatus.paid);
    expect(settlement.amountDuePaise, 2000);
    expect(settlement.amountTenderedPaise, 2500);
    expect(settlement.changeDuePaise, 500);
    expect(settlement.customerId, isNotNull);

    expect(completed.customer, isNotNull);
    expect(completed.customer!.phoneNumber, '+919876543210');
    expect(completed.customer!.displayName, 'Ramesh');

    expect((await products.getById(soap.id))!.stockBaseQuantity, 8);
    final ledger = await products.listStockTransactions(soap.id);
    expect(ledger.last.type, StockTransactionType.sale);
    expect(ledger.last.deltaBaseQuantity, -2);
  });

  test(
    'Cash checkout fails if amount tendered is lower than total due',
    () async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final draft = await bills.createDraft(idempotencyKey: 'idemp-create');

      final withLine = await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 2,
        ),
        billVersion: draft.version,
        idempotencyKey: 'idemp-line',
      );

      expect(
        () => bills.checkout(
          billId: draft.id,
          billVersion: withLine.version,
          request: const CashCheckoutRequest(amountTenderedPaise: 1500),
          idempotencyKey: 'idemp-checkout',
        ),
        throwsA(isA<CashReceivedTooLowException>()),
      );

      expect((await products.getById(soap.id))!.stockBaseQuantity, 10);
      expect((await bills.getById(draft.id))!.status, BillStatus.draft);
    },
  );

  test('UPI checkout requires configured payment profile and writes manual reference', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft(idempotencyKey: 'idemp-create');

    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-line',
    );

    // Fail if UPI not configured
    expect(
      () => bills.checkout(
        billId: draft.id,
        billVersion: withLine.version,
        request: const UpiCheckoutRequest(upiReference: 'UPI-12345'),
        idempotencyKey: 'idemp-checkout',
      ),
      throwsA(isA<UpiNotConfiguredException>()),
    );

    // Configure profile
    await paymentProfiles.updateProfile(
      expectedVersion: 0,
      upiVpa: 'store@upi',
      upiPayeeName: 'Grocery Store',
      idempotencyKey: 'idemp-prof',
    );

    final completed = await bills.checkout(
      billId: draft.id,
      billVersion: withLine.version,
      request: const UpiCheckoutRequest(upiReference: '  UPI-12345  '),
      idempotencyKey: 'idemp-checkout',
    );

    expect(completed.status, BillStatus.completed);
    final settlement = completed.settlement!;
    expect(settlement.method, SettlementMethod.upi);
    expect(settlement.status, SettlementStatus.paid);
    expect(settlement.upiReference, 'UPI-12345');
    expect(settlement.upiConfirmation, 'manual');
    expect(settlement.amountDuePaise, 1000);
    expect(settlement.amountTenderedPaise, 1000);
    expect(settlement.changeDuePaise, 0);
  });

  test(
    'Credit checkout requires customer and sets status to outstanding',
    () async {
      final soap = await products.createProduct(pieceDraft(stock: 10));
      final draft = await bills.createDraft(idempotencyKey: 'idemp-create');

      final withLine = await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 3,
        ),
        billVersion: draft.version,
        idempotencyKey: 'idemp-line',
      );

      final dueDate = DateTime.utc(2026, 12, 31);
      final completed = await bills.checkout(
        billId: draft.id,
        billVersion: withLine.version,
        request: CreditCheckoutRequest(
          customer: const CustomerInput(
            phoneNumber: '+919876543210',
            displayName: 'Priya',
          ),
          creditDueDate: dueDate,
          note: 'Pay at month end',
        ),
        idempotencyKey: 'idemp-credit',
      );

      expect(completed.status, BillStatus.completed);
      final settlement = completed.settlement!;
      expect(settlement.method, SettlementMethod.credit);
      expect(settlement.status, SettlementStatus.outstanding);
      expect(settlement.amountDuePaise, 3000);
      expect(settlement.amountTenderedPaise, 0);
      expect(settlement.changeDuePaise, 0);
      expect(settlement.note, 'Pay at month end');
      expect(completed.customer!.displayName, 'Priya');
    },
  );

  test('Credit checkout rejects past due date', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft(idempotencyKey: 'idemp-create');

    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-line',
    );

    expect(
      () => bills.checkout(
        billId: draft.id,
        billVersion: withLine.version,
        request: CreditCheckoutRequest(
          customer: const CustomerInput(
            phoneNumber: '+919876543210',
            displayName: 'Priya',
          ),
          creditDueDate: DateTime(2020, 1, 1),
        ),
        idempotencyKey: 'idemp-credit-past',
      ),
      throwsA(isA<InvalidCreditDueDateException>()),
    );
  });

  test('checkout rejects empty bill', () async {
    final draft = await bills.createDraft(idempotencyKey: 'idemp-create');
    expect(
      () => bills.checkout(
        billId: draft.id,
        billVersion: draft.version,
        request: const CashCheckoutRequest(amountTenderedPaise: 1000),
        idempotencyKey: 'idemp-empty',
      ),
      throwsA(isA<EmptyBillException>()),
    );
  });

  test('shortage names the product with aggregate required quantity', () async {
    final rice = await products.createProduct(
      const ProductDraft(
        barcode: 'rice-shortage',
        name: 'Rice',
        costPricePaise: 4000,
        defaultSellingPricePaise: 6000,
        baseUnit: BaseUnit.gram,
        openingStockBaseQuantity: 25000,
        sellingOptions: [
          SellingOptionDraft(
            label: 'Loose',
            baseUnitsPerInputUnit: 1000,
            pricePaise: 6000,
            pricedBaseQuantity: 1000,
            kind: SellingOptionKind.measured,
          ),
          SellingOptionDraft(
            label: 'Sack',
            baseUnitsPerInputUnit: 25000,
            pricePaise: 135000,
            pricedBaseQuantity: 25000,
            kind: SellingOptionKind.fixed,
          ),
        ],
      ),
    );
    final loose = rice.sellingOptions.firstWhere((o) => o.label == 'Loose');
    final sack = rice.sellingOptions.firstWhere((o) => o.label == 'Sack');
    final draft = await bills.createDraft(idempotencyKey: 'k-create');
    final first = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: sack,
        baseQuantity: 25000,
      ),
      billVersion: draft.version,
      idempotencyKey: 'k-1',
    );
    final second = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: loose,
        baseQuantity: 5000,
      ),
      billVersion: first.version,
      idempotencyKey: 'k-2',
    );

    final blockBills = DriftBillingRepository(
      database,
      stockPolicy: StockPolicy.block,
    );
    try {
      await blockBills.checkout(
        billId: draft.id,
        billVersion: second.version,
        request: const CashCheckoutRequest(amountTenderedPaise: 200000),
        idempotencyKey: 'k-pay',
      );
      fail('should throw');
    } on InsufficientStockException catch (e) {
      expect(e.shortage.productId, rice.id);
      expect(e.shortage.availableBaseQuantity, 25000);
      expect(e.shortage.requiredBaseQuantity, 30000);
    }
  });

  test('failed checkout rolls back stock, settlement, and bill', () async {
    final blockBills = DriftBillingRepository(
      database,
      stockPolicy: StockPolicy.block,
    );
    final soap = await products.createProduct(pieceDraft(stock: 1));
    final draft = await blockBills.createDraft(idempotencyKey: 'idemp-create');

    final withLine = await blockBills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 5,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-line',
    );

    expect(
      () => blockBills.checkout(
        billId: draft.id,
        billVersion: withLine.version,
        request: const CashCheckoutRequest(amountTenderedPaise: 5000),
        idempotencyKey: 'idemp-fail',
      ),
      throwsA(isA<InsufficientStockException>()),
    );

    expect((await products.getById(soap.id))!.stockBaseQuantity, 1);
    final reload = await blockBills.getById(draft.id);
    expect(reload!.status, BillStatus.draft);
    expect(reload.settlement, isNull);
  });

  test('checkout allows selling below zero under allow policy', () async {
    final allowBills = DriftBillingRepository(
      database,
      stockPolicy: StockPolicy.allow,
    );
    final soap = await products.createProduct(pieceDraft(stock: 0));
    final draft = await allowBills.createDraft(
      idempotencyKey: 'idemp-allow-create',
    );
    final withLine = await allowBills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-allow-line',
    );

    final completed = await allowBills.checkout(
      billId: draft.id,
      billVersion: withLine.version,
      request: const CashCheckoutRequest(amountTenderedPaise: 2000),
      idempotencyKey: 'idemp-allow-pay',
    );

    expect(completed.status, BillStatus.completed);
    expect((await products.getById(soap.id))!.stockBaseQuantity, -2);
  });

  test(
    'checkout allows selling below zero under default warn policy',
    () async {
      final soap = await products.createProduct(pieceDraft(stock: 1));
      final draft = await bills.createDraft(
        idempotencyKey: 'idemp-warn-create',
      );
      final withLine = await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 3,
        ),
        billVersion: draft.version,
        idempotencyKey: 'idemp-warn-line',
      );

      final completed = await bills.checkout(
        billId: draft.id,
        billVersion: withLine.version,
        request: const CashCheckoutRequest(amountTenderedPaise: 3000),
        idempotencyKey: 'idemp-warn-pay',
      );

      expect(completed.status, BillStatus.completed);
      expect((await products.getById(soap.id))!.stockBaseQuantity, -2);
      final txs = await products.listStockTransactions(soap.id);
      expect(txs.last.type, StockTransactionType.sale);
      expect(txs.last.deltaBaseQuantity, -3);
    },
  );

  test('cancelling a draft prevents edits and increments version', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft(idempotencyKey: 'idemp-create');
    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-line',
    );

    final cancelled = await bills.cancelDraft(
      billId: draft.id,
      billVersion: withLine.version,
      idempotencyKey: 'idemp-cancel',
    );

    expect(cancelled.status, BillStatus.cancelled);
    expect(cancelled.version, withLine.version + 1);
    expect(
      () => bills.removeLine(
        billId: draft.id,
        billVersion: cancelled.version,
        lineId: withLine.lines.single.id,
        idempotencyKey: 'idemp-remove',
      ),
      throwsA(isA<BillNotDraftException>()),
    );
  });

  test('updates line quantity and recalculates line total', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft(idempotencyKey: 'idemp-create');
    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-line',
    );

    final updated = await bills.updateLineQuantity(
      billId: draft.id,
      billVersion: withLine.version,
      lineId: withLine.lines.single.id,
      baseQuantity: 4,
      idempotencyKey: 'idemp-update',
    );

    expect(updated.lines.single.baseQuantity, 4);
    expect(updated.lines.single.lineTotalPaise, 4000);
    expect(updated.totalPaise, 4000);
    expect(updated.version, withLine.version + 1);
  });

  test('updating line quantity to zero removes the line', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft(idempotencyKey: 'idemp-create');
    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-line',
    );

    final updated = await bills.updateLineQuantity(
      billId: draft.id,
      billVersion: withLine.version,
      lineId: withLine.lines.single.id,
      baseQuantity: 0,
      idempotencyKey: 'idemp-update',
    );

    expect(updated.lines, isEmpty);
    expect(updated.totalPaise, 0);
  });

  test('an inactive product cannot be added to a bill', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final off = await products.deactivateProduct(soap, idempotencyKey: 'k-off');
    final draft = await bills.createDraft(idempotencyKey: 'k-create');

    await expectLater(
      bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: off,
          sellingOption: off.sellingOptions.single,
          baseQuantity: 1,
        ),
        billVersion: draft.version,
        idempotencyKey: 'k-add',
      ),
      throwsA(isA<ProductInactiveException>()),
    );
    expect((await bills.getById(draft.id))!.lines, isEmpty);
  });

  test(
    'an inactive product keeps its line quantity but not a new option',
    () async {
      final rice = await products.createProduct(
        const ProductDraft(
          barcode: 'rice-inactive',
          name: 'Rice',
          costPricePaise: 4000,
          defaultSellingPricePaise: 6000,
          baseUnit: BaseUnit.gram,
          openingStockBaseQuantity: 100000,
          sellingOptions: [
            SellingOptionDraft(
              label: 'kg',
              baseUnitsPerInputUnit: 1000,
              pricePaise: 6000,
              pricedBaseQuantity: 1000,
              kind: SellingOptionKind.measured,
            ),
            SellingOptionDraft(
              label: 'sack',
              baseUnitsPerInputUnit: 25000,
              pricePaise: 135000,
              pricedBaseQuantity: 25000,
              kind: SellingOptionKind.fixed,
            ),
          ],
        ),
      );
      final kg = rice.sellingOptions.firstWhere((o) => o.label == 'kg');
      final sack = rice.sellingOptions.firstWhere((o) => o.label == 'sack');
      final draft = await bills.createDraft(idempotencyKey: 'k-create');
      final withLine = await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: rice,
          sellingOption: kg,
          baseQuantity: 25000,
        ),
        billVersion: draft.version,
        idempotencyKey: 'k-add',
      );
      await products.deactivateProduct(rice, idempotencyKey: 'k-off');
      final lineId = withLine.lines.single.id;

      await expectLater(
        bills.updateLineQuantity(
          billId: draft.id,
          billVersion: withLine.version,
          lineId: lineId,
          baseQuantity: 25000,
          sellingOptionId: sack.id,
          idempotencyKey: 'k-swap',
        ),
        throwsA(isA<ProductInactiveException>()),
      );
      final unchanged = (await bills.getById(draft.id))!;
      expect(unchanged.version, withLine.version);
      expect(unchanged.lines.single.sellingOptionId, kg.id);

      final edited = await bills.updateLineQuantity(
        billId: draft.id,
        billVersion: withLine.version,
        lineId: lineId,
        baseQuantity: 5000,
        idempotencyKey: 'k-qty',
      );
      expect(edited.lines.single.baseQuantity, 5000);
    },
  );

  group('option replacement', () {
    Future<Product> riceWithSack() => products.createProduct(
      const ProductDraft(
        barcode: 'rice-multi',
        name: 'Rice',
        costPricePaise: 4000,
        defaultSellingPricePaise: 6000,
        baseUnit: BaseUnit.gram,
        openingStockBaseQuantity: 200000,
        sellingOptions: [
          SellingOptionDraft(
            label: 'kg',
            baseUnitsPerInputUnit: 1000,
            pricePaise: 6000,
            pricedBaseQuantity: 1000,
            kind: SellingOptionKind.measured,
          ),
          SellingOptionDraft(
            label: 'sack',
            baseUnitsPerInputUnit: 25000,
            pricePaise: 135000,
            pricedBaseQuantity: 25000,
            kind: SellingOptionKind.fixed,
          ),
        ],
      ),
    );

    test(
      'replaces the option in one update and re-snapshots the line',
      () async {
        final rice = await riceWithSack();
        final kg = rice.sellingOptions.firstWhere((o) => o.label == 'kg');
        final sack = rice.sellingOptions.firstWhere((o) => o.label == 'sack');
        final draft = await bills.createDraft(idempotencyKey: 'k-create');
        final withLine = await bills.addLine(
          AddBillLine(
            billId: draft.id,
            product: rice,
            sellingOption: kg,
            baseQuantity: 25000,
          ),
          billVersion: draft.version,
          idempotencyKey: 'k-add',
        );

        final updated = await bills.updateLineQuantity(
          billId: draft.id,
          billVersion: withLine.version,
          lineId: withLine.lines.single.id,
          baseQuantity: 25000,
          sellingOptionId: sack.id,
          idempotencyKey: 'k-swap',
        );

        expect(updated.version, withLine.version + 1);
        expect(updated.lines, hasLength(1));
        final line = updated.lines.single;
        expect(line.sellingOptionId, sack.id);
        expect(line.sellingOptionLabel, 'sack');
        expect(line.sellingOptionKind, SellingOptionKind.fixed);
        expect(line.baseUnitsPerInputUnit, 25000);
        expect(line.lineTotalPaise, 135000);
        expect(updated.totalPaise, 135000);
      },
    );

    test('merges into an existing target line', () async {
      final rice = await riceWithSack();
      final kg = rice.sellingOptions.firstWhere((o) => o.label == 'kg');
      final sack = rice.sellingOptions.firstWhere((o) => o.label == 'sack');
      final draft = await bills.createDraft(idempotencyKey: 'k-create');
      final withSack = await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: rice,
          sellingOption: sack,
          baseQuantity: 25000,
        ),
        billVersion: draft.version,
        idempotencyKey: 'k-add-sack',
      );
      final withBoth = await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: rice,
          sellingOption: kg,
          baseQuantity: 5000,
        ),
        billVersion: withSack.version,
        idempotencyKey: 'k-add-kg',
      );
      final kgLine = withBoth.lines.firstWhere(
        (l) => l.sellingOptionId == kg.id,
      );

      final updated = await bills.updateLineQuantity(
        billId: draft.id,
        billVersion: withBoth.version,
        lineId: kgLine.id,
        baseQuantity: 25000,
        sellingOptionId: sack.id,
        idempotencyKey: 'k-merge',
      );

      expect(updated.lines, hasLength(1));
      expect(updated.lines.single.baseQuantity, 50000);
      expect(updated.lines.single.lineTotalPaise, 270000);
      expect(updated.totalPaise, 270000);
    });

    test(
      'rejects a non-multiple for a fixed target and leaves the line',
      () async {
        final rice = await riceWithSack();
        final kg = rice.sellingOptions.firstWhere((o) => o.label == 'kg');
        final sack = rice.sellingOptions.firstWhere((o) => o.label == 'sack');
        final draft = await bills.createDraft(idempotencyKey: 'k-create');
        final withLine = await bills.addLine(
          AddBillLine(
            billId: draft.id,
            product: rice,
            sellingOption: kg,
            baseQuantity: 30000,
          ),
          billVersion: draft.version,
          idempotencyKey: 'k-add',
        );

        await expectLater(
          bills.updateLineQuantity(
            billId: draft.id,
            billVersion: withLine.version,
            lineId: withLine.lines.single.id,
            baseQuantity: 30000,
            sellingOptionId: sack.id,
            idempotencyKey: 'k-bad',
          ),
          throwsA(isA<InvalidFixedQuantityException>()),
        );

        final after = (await bills.getById(draft.id))!;
        expect(after.version, withLine.version);
        expect(after.lines.single.sellingOptionId, kg.id);
      },
    );
  });

  test('round-trips sellingOptionKind and productBaseUnit for measured gram and fixed sack lines', () async {
    final rice = await products.createProduct(
      ProductDraft(
        barcode: 'rice-sack-code',
        name: 'Rice',
        costPricePaise: 4000,
        defaultSellingPricePaise: 5300,
        baseUnit: BaseUnit.gram,
        openingStockBaseQuantity: 50000,
        sellingOptions: const [
          SellingOptionDraft(
            label: 'kg',
            baseUnitsPerInputUnit: 1000,
            pricePaise: 5300,
            pricedBaseQuantity: 1000,
            kind: SellingOptionKind.measured,
          ),
          SellingOptionDraft(
            label: '25kg Sack',
            baseUnitsPerInputUnit: 25000,
            pricePaise: 125000,
            pricedBaseQuantity: 25000,
            kind: SellingOptionKind.fixed,
          ),
        ],
      ),
    );

    final draft = await bills.createDraft(idempotencyKey: 'idemp-draft-snap');
    final withMeasured = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: rice.sellingOptions[0],
        baseQuantity: 750,
      ),
      billVersion: draft.version,
      idempotencyKey: 'idemp-line-measured',
    );

    await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: rice.sellingOptions[1],
        baseQuantity: 25000,
      ),
      billVersion: withMeasured.version,
      idempotencyKey: 'idemp-line-fixed',
    );

    final loaded = await bills.getById(draft.id);
    expect(loaded, isNotNull);
    expect(loaded!.lines, hasLength(2));

    final measuredLine = loaded.lines.firstWhere(
      (l) => l.sellingOptionLabel == 'kg',
    );
    expect(measuredLine.sellingOptionKind, SellingOptionKind.measured);
    expect(measuredLine.productBaseUnit, BaseUnit.gram);

    final fixedLine = loaded.lines.firstWhere(
      (l) => l.sellingOptionLabel == '25kg Sack',
    );
    expect(fixedLine.sellingOptionKind, SellingOptionKind.fixed);
    expect(fixedLine.productBaseUnit, BaseUnit.gram);
  });
}

ProductDraft pieceDraft({int stock = 0}) {
  return ProductDraft(
    barcode: 'soap-code',
    name: 'Soap',
    costPricePaise: 800,
    defaultSellingPricePaise: 1000,
    baseUnit: BaseUnit.piece,
    openingStockBaseQuantity: stock,
    sellingOptions: const [
      SellingOptionDraft(
        label: 'piece',
        baseUnitsPerInputUnit: 1,
        pricePaise: 1000,
        pricedBaseQuantity: 1,
        kind: SellingOptionKind.fixed,
      ),
    ],
  );
}

ProductDraft riceDraft({int stock = 0}) {
  return ProductDraft(
    barcode: 'rice-code',
    name: 'Rice',
    costPricePaise: 4000,
    defaultSellingPricePaise: 5300,
    baseUnit: BaseUnit.gram,
    openingStockBaseQuantity: stock,
    sellingOptions: const [
      SellingOptionDraft(
        label: 'kg',
        baseUnitsPerInputUnit: 1000,
        pricePaise: 5300,
        pricedBaseQuantity: 1000,
        kind: SellingOptionKind.measured,
      ),
    ],
  );
}
