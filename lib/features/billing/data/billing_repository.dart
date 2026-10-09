import 'package:drift/drift.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:uuid/uuid.dart';

abstract interface class BillingRepository {
  Stream<List<Bill>> watchDrafts();

  Future<List<Bill>> listDrafts();

  Future<Bill?> getById(String id);

  Future<Bill> createDraft({String? idempotencyKey});

  Future<Bill> addLine(AddBillLine input, {String? idempotencyKey});

  Future<Bill> updateLineQuantity({
    required String lineId,
    required int baseQuantity,
    String? idempotencyKey,
  });

  Future<Bill> removeLine(String lineId, {String? idempotencyKey});

  Future<Bill> completeBill(String billId, {String? idempotencyKey});

  Future<Bill> cancelDraft(String billId, {String? idempotencyKey});
}

final class DriftBillingRepository implements BillingRepository {
  DriftBillingRepository(this._database, {Uuid? uuid, DateTime Function()? now})
    : _uuid = uuid ?? const Uuid(),
      _now = now ?? (() => DateTime.now().toUtc());

  final AppDatabase _database;
  final Uuid _uuid;
  final DateTime Function() _now;

  @override
  Future<List<Bill>> listDrafts() async {
    final statement = _database.select(_database.bills)
      ..where((table) => table.status.equals(BillStatus.draft.name))
      ..orderBy([(table) => OrderingTerm.desc(table.number)]);
    final rows = await statement.get();
    return Future.wait(rows.map(_loadBill));
  }

  @override
  Stream<List<Bill>> watchDrafts() {
    final statement = _database.select(_database.bills)
      ..where((table) => table.status.equals(BillStatus.draft.name))
      ..orderBy([(table) => OrderingTerm.desc(table.number)]);
    return statement.watch().asyncMap(
      (rows) => Future.wait(rows.map(_loadBill)),
    );
  }

  @override
  Future<Bill?> getById(String id) async {
    final row = await (_database.select(
      _database.bills,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    return row == null ? null : _loadBill(row);
  }

  @override
  Future<Bill> createDraft({String? idempotencyKey}) async {
    final id = _uuid.v4();
    await _database.transaction(() async {
      final maximum = _database.bills.number.max();
      final maxRow = await (_database.selectOnly(
        _database.bills,
      )..addColumns([maximum])).getSingle();
      final nextNumber = (maxRow.read(maximum) ?? 0) + 1;
      final timestamp = _now();
      await _database
          .into(_database.bills)
          .insert(
            BillsCompanion.insert(
              id: id,
              number: nextNumber,
              status: BillStatus.draft.name,
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
    });
    return (await getById(id))!;
  }

  @override
  Future<Bill> addLine(AddBillLine input, {String? idempotencyKey}) async {
    if (input.baseQuantity <= 0) {
      throw const ValidationException('Bill quantity must be positive');
    }
    await _database.transaction(() async {
      final bill = await _requireDraft(input.billId);
      final product = await (_database.select(
        _database.products,
      )..where((table) => table.id.equals(input.product.id))).getSingleOrNull();
      if (product == null) {
        throw const NotFoundException('Product not found');
      }
      final option =
          await (_database.select(_database.sellingOptions)..where(
                (table) =>
                    table.id.equals(input.sellingOption.id) &
                    table.productId.equals(product.id),
              ))
              .getSingleOrNull();
      if (option == null) {
        throw const ValidationException(
          'Selling option is no longer available',
        );
      }

      final existing =
          await (_database.select(_database.billLines)..where(
                (table) =>
                    table.billId.equals(input.billId) &
                    table.productId.equals(product.id) &
                    table.sellingOptionId.equals(option.id) &
                    table.unitPricePaise.equals(option.pricePaise) &
                    table.pricedBaseQuantity.equals(option.pricedBaseQuantity),
              ))
              .getSingleOrNull();
      if (existing == null) {
        await _database
            .into(_database.billLines)
            .insert(
              BillLinesCompanion.insert(
                id: _uuid.v4(),
                billId: input.billId,
                productId: product.id,
                productName: product.name,
                sellingOptionId: option.id,
                sellingOptionLabel: option.label,
                baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
                baseQuantity: input.baseQuantity,
                unitPricePaise: option.pricePaise,
                pricedBaseQuantity: option.pricedBaseQuantity,
                lineTotalPaise: priceForBaseQuantity(
                  baseQuantity: input.baseQuantity,
                  pricePaise: option.pricePaise,
                  pricedBaseQuantity: option.pricedBaseQuantity,
                ),
                createdAt: _now(),
              ),
            );
      } else {
        final combinedQuantity = existing.baseQuantity + input.baseQuantity;
        await (_database.update(
          _database.billLines,
        )..where((table) => table.id.equals(existing.id))).write(
          BillLinesCompanion(
            baseQuantity: Value(combinedQuantity),
            lineTotalPaise: Value(
              priceForBaseQuantity(
                baseQuantity: combinedQuantity,
                pricePaise: existing.unitPricePaise,
                pricedBaseQuantity: existing.pricedBaseQuantity,
              ),
            ),
          ),
        );
      }
      await _touchBill(bill.id);
    });
    return (await getById(input.billId))!;
  }

  @override
  Future<Bill> updateLineQuantity({
    required String lineId,
    required int baseQuantity,
    String? idempotencyKey,
  }) async {
    if (baseQuantity <= 0) {
      return removeLine(lineId);
    }
    late String billId;
    await _database.transaction(() async {
      final line = await (_database.select(
        _database.billLines,
      )..where((table) => table.id.equals(lineId))).getSingleOrNull();
      if (line == null) {
        throw const NotFoundException('Bill line not found');
      }
      billId = line.billId;
      await _requireDraft(billId);
      await (_database.update(
        _database.billLines,
      )..where((table) => table.id.equals(lineId))).write(
        BillLinesCompanion(
          baseQuantity: Value(baseQuantity),
          lineTotalPaise: Value(
            priceForBaseQuantity(
              baseQuantity: baseQuantity,
              pricePaise: line.unitPricePaise,
              pricedBaseQuantity: line.pricedBaseQuantity,
            ),
          ),
        ),
      );
      await _touchBill(billId);
    });
    return (await getById(billId))!;
  }

  @override
  Future<Bill> removeLine(String lineId, {String? idempotencyKey}) async {
    late String billId;
    await _database.transaction(() async {
      final line = await (_database.select(
        _database.billLines,
      )..where((table) => table.id.equals(lineId))).getSingleOrNull();
      if (line == null) {
        throw const NotFoundException('Bill line not found');
      }
      billId = line.billId;
      await _requireDraft(billId);
      await (_database.delete(
        _database.billLines,
      )..where((table) => table.id.equals(lineId))).go();
      await _touchBill(billId);
    });
    return (await getById(billId))!;
  }

  @override
  Future<Bill> completeBill(String billId, {String? idempotencyKey}) async {
    await _database.transaction(() async {
      final bill = await _requireDraft(billId);
      final lines = await (_database.select(
        _database.billLines,
      )..where((table) => table.billId.equals(billId))).get();
      if (lines.isEmpty) {
        throw const ValidationException(
          'A bill must contain at least one item',
        );
      }

      final requiredByProduct = <String, int>{};
      for (final line in lines) {
        requiredByProduct.update(
          line.productId,
          (quantity) => quantity + line.baseQuantity,
          ifAbsent: () => line.baseQuantity,
        );
      }

      final productRows = <String, ProductRow>{};
      for (final entry in requiredByProduct.entries) {
        final product = await (_database.select(
          _database.products,
        )..where((table) => table.id.equals(entry.key))).getSingleOrNull();
        if (product == null) {
          throw const NotFoundException('A billed product no longer exists');
        }
        if (product.stockBaseQuantity < entry.value) {
          throw InsufficientStockException(
            'Insufficient stock for ${product.name}',
          );
        }
        productRows[entry.key] = product;
      }

      final timestamp = _now();
      for (final entry in requiredByProduct.entries) {
        final product = productRows[entry.key]!;
        await (_database.update(
          _database.products,
        )..where((table) => table.id.equals(product.id))).write(
          ProductsCompanion(
            stockBaseQuantity: Value(product.stockBaseQuantity - entry.value),
            updatedAt: Value(timestamp),
          ),
        );
        await _database
            .into(_database.stockTransactions)
            .insert(
              StockTransactionsCompanion.insert(
                id: _uuid.v4(),
                productId: product.id,
                deltaBaseQuantity: -entry.value,
                type: StockTransactionType.sale.name,
                reason: Value('Bill #${bill.number}'),
                createdAt: timestamp,
              ),
            );
      }

      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billId))).write(
        BillsCompanion(
          status: Value(BillStatus.completed.name),
          updatedAt: Value(timestamp),
          completedAt: Value(timestamp),
        ),
      );
    });
    return (await getById(billId))!;
  }

  @override
  Future<Bill> cancelDraft(String billId, {String? idempotencyKey}) async {
    await _database.transaction(() async {
      await _requireDraft(billId);
      await (_database.update(
        _database.bills,
      )..where((table) => table.id.equals(billId))).write(
        BillsCompanion(
          status: Value(BillStatus.cancelled.name),
          updatedAt: Value(_now()),
        ),
      );
    });
    return (await getById(billId))!;
  }

  Future<BillRow> _requireDraft(String billId) async {
    final bill = await (_database.select(
      _database.bills,
    )..where((table) => table.id.equals(billId))).getSingleOrNull();
    if (bill == null) {
      throw const NotFoundException('Bill not found');
    }
    if (bill.status != BillStatus.draft.name) {
      throw const ValidationException('Only draft bills can be changed');
    }
    return bill;
  }

  Future<void> _touchBill(String billId) async {
    await (_database.update(_database.bills)
          ..where((table) => table.id.equals(billId)))
        .write(BillsCompanion(updatedAt: Value(_now())));
  }

  Future<Bill> _loadBill(BillRow row) async {
    final lineRows =
        await (_database.select(_database.billLines)
              ..where((table) => table.billId.equals(row.id))
              ..orderBy([(table) => OrderingTerm.asc(table.createdAt)]))
            .get();
    return Bill(
      id: row.id,
      number: row.number,
      status: BillStatus.values.byName(row.status),
      lines: lineRows.map(_mapLine).toList(growable: false),
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      completedAt: row.completedAt?.toUtc(),
    );
  }

  BillLine _mapLine(BillLineRow row) {
    return BillLine(
      id: row.id,
      billId: row.billId,
      productId: row.productId,
      productName: row.productName,
      sellingOptionId: row.sellingOptionId,
      sellingOptionLabel: row.sellingOptionLabel,
      baseUnitsPerInputUnit: row.baseUnitsPerInputUnit,
      baseQuantity: row.baseQuantity,
      unitPricePaise: row.unitPricePaise,
      pricedBaseQuantity: row.pricedBaseQuantity,
      lineTotalPaise: row.lineTotalPaise,
      createdAt: row.createdAt.toUtc(),
    );
  }
}
