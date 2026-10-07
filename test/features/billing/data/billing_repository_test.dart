import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

void main() {
  late AppDatabase database;
  late DriftProductRepository products;
  late DriftBillingRepository bills;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    products = DriftProductRepository(database);
    bills = DriftBillingRepository(database);
  });

  tearDown(() => database.close());

  test('creates multiple numbered draft bills', () async {
    final first = await bills.createDraft();
    final second = await bills.createDraft();
    final drafts = await bills.watchDrafts().first;

    expect(first.number, 1);
    expect(second.number, 2);
    expect(drafts.map((bill) => bill.id), [second.id, first.id]);
    expect(drafts.every((bill) => bill.status == BillStatus.draft), isTrue);
  });

  test('adds whole and loose lines with exact totals', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final rice = await products.createProduct(riceDraft(stock: 10000));
    final draft = await bills.createDraft();

    await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      ),
    );
    final updated = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: rice.sellingOptions.single,
        baseQuantity: 500,
      ),
    );

    expect(updated.lines, hasLength(2));
    expect(updated.lines.map((line) => line.lineTotalPaise), [1000, 2650]);
    expect(updated.totalPaise, 3650);
  });

  test('merges repeated compatible lines', () async {
    final rice = await products.createProduct(riceDraft(stock: 10000));
    final draft = await bills.createDraft();

    await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: rice.sellingOptions.single,
        baseQuantity: 500,
      ),
    );
    final updated = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: rice.sellingOptions.single,
        baseQuantity: 500,
      ),
    );

    expect(updated.lines, hasLength(1));
    expect(updated.lines.single.baseQuantity, 1000);
    expect(updated.lines.single.lineTotalPaise, 5300);
  });

  test('keeps bill lines independent across drafts', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final first = await bills.createDraft();
    final second = await bills.createDraft();

    await bills.addLine(
      AddBillLine(
        billId: first.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
    );

    expect((await bills.getById(first.id))!.lines, hasLength(1));
    expect((await bills.getById(second.id))!.lines, isEmpty);
  });

  test('drafts remain available through a reconstructed repository', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft();
    await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
    );

    final reconstructed = DriftBillingRepository(database);
    final loaded = await reconstructed.getById(draft.id);

    expect(loaded?.lines.single.productName, 'Soap');
    expect(loaded?.totalPaise, 2000);
  });

  test('completed bill lines retain product and price snapshots', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft();
    await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      ),
    );
    await bills.completeBill(draft.id);
    await products.updateProduct(
      soap.copyWith(
        name: 'Premium Soap',
        defaultSellingPricePaise: 2500,
        sellingOptions: [
          SellingOption(
            id: soap.sellingOptions.single.id,
            productId: soap.id,
            label: 'piece',
            baseUnitsPerInputUnit: 1,
            pricePaise: 2500,
            pricedBaseQuantity: 1,
            sortOrder: 0,
          ),
        ],
      ),
    );

    final completed = await bills.getById(draft.id);

    expect(completed?.status, BillStatus.completed);
    expect(completed?.lines.single.productName, 'Soap');
    expect(completed?.lines.single.unitPricePaise, 1000);
    expect(completed?.lines.single.lineTotalPaise, 1000);
  });

  test('completion deducts stock and writes a sale transaction', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft();
    await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 3,
      ),
    );

    final completed = await bills.completeBill(draft.id);

    expect(completed.status, BillStatus.completed);
    expect((await products.getById(soap.id))!.stockBaseQuantity, 7);
    final ledger = await products.listStockTransactions(soap.id);
    expect(ledger.last.type, StockTransactionType.sale);
    expect(ledger.last.deltaBaseQuantity, -3);
  });

  test('failed completion rolls back every stock deduction', () async {
    final soap = await products.createProduct(pieceDraft(stock: 5));
    final rice = await products.createProduct(riceDraft(stock: 100));
    final draft = await bills.createDraft();
    await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
    );
    await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: rice,
        sellingOption: rice.sellingOptions.single,
        baseQuantity: 500,
      ),
    );

    expect(
      () => bills.completeBill(draft.id),
      throwsA(isA<InsufficientStockException>()),
    );

    expect((await products.getById(soap.id))!.stockBaseQuantity, 5);
    expect((await products.getById(rice.id))!.stockBaseQuantity, 100);
    expect((await bills.getById(draft.id))!.status, BillStatus.draft);
  });

  test('only the first competing draft can consume limited stock', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final first = await bills.createDraft();
    final second = await bills.createDraft();
    for (final draft in [first, second]) {
      await bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 6,
        ),
      );
    }

    await bills.completeBill(first.id);

    expect(
      () => bills.completeBill(second.id),
      throwsA(isA<InsufficientStockException>()),
    );
    expect((await products.getById(soap.id))!.stockBaseQuantity, 4);
    expect((await bills.getById(second.id))!.status, BillStatus.draft);
  });

  test('cancelling a draft does not deduct stock and prevents edits', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft();
    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
    );

    final cancelled = await bills.cancelDraft(draft.id);

    expect(cancelled.status, BillStatus.cancelled);
    expect((await products.getById(soap.id))!.stockBaseQuantity, 10);
    expect(
      () => bills.removeLine(withLine.lines.single.id),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => bills.addLine(
        AddBillLine(
          billId: draft.id,
          product: soap,
          sellingOption: soap.sellingOptions.single,
          baseQuantity: 1,
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('completed bills reject further edits', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft();
    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      ),
    );
    await bills.completeBill(draft.id);

    expect(
      () => bills.removeLine(withLine.lines.single.id),
      throwsA(isA<ValidationException>()),
    );
  });

  test('updates line quantity and recalculates line total', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft();
    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 1,
      ),
    );

    final updated = await bills.updateLineQuantity(
      lineId: withLine.lines.single.id,
      baseQuantity: 4,
    );

    expect(updated.lines.single.baseQuantity, 4);
    expect(updated.lines.single.lineTotalPaise, 4000);
    expect(updated.totalPaise, 4000);
  });

  test('updating line quantity to zero or less removes the line', () async {
    final soap = await products.createProduct(pieceDraft(stock: 10));
    final draft = await bills.createDraft();
    final withLine = await bills.addLine(
      AddBillLine(
        billId: draft.id,
        product: soap,
        sellingOption: soap.sellingOptions.single,
        baseQuantity: 2,
      ),
    );

    final updated = await bills.updateLineQuantity(
      lineId: withLine.lines.single.id,
      baseQuantity: 0,
    );

    expect(updated.lines, isEmpty);
    expect(updated.totalPaise, 0);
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
      ),
    ],
  );
}
