import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart' as quantity;
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

final class BillingController {
  BillingController({
    required this.billingRepository,
    required this.productRepository,
    this.invalidateDrafts,
  });

  final BillingRepository billingRepository;
  final ProductRepository productRepository;
  final void Function()? invalidateDrafts;

  Future<Bill> createDraft({String? idempotencyKey}) async {
    final draft = await billingRepository.createDraft(
      idempotencyKey: idempotencyKey,
    );
    invalidateDrafts?.call();
    return draft;
  }

  Future<Product?> findByBarcode(String barcode) {
    return productRepository.findByBarcode(barcode);
  }

  bool requiresQuantity(Product product) {
    if (product.baseUnit != quantity.BaseUnit.piece) return true;
    if (product.sellingOptions.length != 1) return true;
    final option = product.sellingOptions.single;
    return option.baseUnitsPerInputUnit != 1 || option.pricedBaseQuantity != 1;
  }

  int parseBaseQuantity(SellingOption option, String input) {
    try {
      return quantity.parseBaseQuantity(
        input: input,
        baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
      );
    } on ArgumentError catch (error) {
      if (error.message.toString().contains('cannot be represented')) {
        throw const ValidationException(
          'Quantity is smaller than the base unit',
        );
      }
      throw const ValidationException('Enter a positive quantity');
    }
  }

  Future<Bill> addWholeProduct({
    required String billId,
    required Product product,
    String? idempotencyKey,
  }) {
    return addProduct(
      billId: billId,
      product: product,
      sellingOption: product.sellingOptions.single,
      quantityInput: '1',
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Bill> addProduct({
    required String billId,
    required Product product,
    required SellingOption sellingOption,
    required String quantityInput,
    String? idempotencyKey,
  }) async {
    final baseQuantity = parseBaseQuantity(sellingOption, quantityInput);
    final bill = await billingRepository.addLine(
      AddBillLine(
        billId: billId,
        product: product,
        sellingOption: sellingOption,
        baseQuantity: baseQuantity,
      ),
      idempotencyKey: idempotencyKey,
    );
    invalidateDrafts?.call();
    return bill;
  }

  Future<Bill> updateLineQuantity({
    required String lineId,
    required int baseQuantity,
    String? idempotencyKey,
  }) async {
    final bill = await billingRepository.updateLineQuantity(
      lineId: lineId,
      baseQuantity: baseQuantity,
      idempotencyKey: idempotencyKey,
    );
    invalidateDrafts?.call();
    return bill;
  }

  Future<Bill> incrementLine(BillLine line, {String? idempotencyKey}) {
    final step = line.baseUnitsPerInputUnit > 0
        ? line.baseUnitsPerInputUnit
        : 1;
    return updateLineQuantity(
      lineId: line.id,
      baseQuantity: line.baseQuantity + step,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Bill> decrementLine(BillLine line, {String? idempotencyKey}) {
    final step = line.baseUnitsPerInputUnit > 0
        ? line.baseUnitsPerInputUnit
        : 1;
    final newQuantity = line.baseQuantity - step;
    if (newQuantity <= 0) {
      return removeLine(line.id, idempotencyKey: idempotencyKey);
    }
    return updateLineQuantity(
      lineId: line.id,
      baseQuantity: newQuantity,
      idempotencyKey: idempotencyKey,
    );
  }

  int parseLineBaseQuantity(BillLine line, String input) {
    try {
      return quantity.parseBaseQuantity(
        input: input,
        baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
      );
    } on ArgumentError catch (error) {
      if (error.message.toString().contains('cannot be represented')) {
        throw const ValidationException(
          'Quantity is smaller than the base unit',
        );
      }
      throw const ValidationException('Enter a positive quantity');
    }
  }

  Future<Bill> removeLine(String lineId, {String? idempotencyKey}) async {
    final bill = await billingRepository.removeLine(
      lineId,
      idempotencyKey: idempotencyKey,
    );
    invalidateDrafts?.call();
    return bill;
  }

  Future<Bill> completeBill(String billId, {String? idempotencyKey}) async {
    final bill = await billingRepository.completeBill(
      billId,
      idempotencyKey: idempotencyKey,
    );
    invalidateDrafts?.call();
    return bill;
  }

  Future<Bill> cancelDraft(String billId, {String? idempotencyKey}) async {
    final bill = await billingRepository.cancelDraft(
      billId,
      idempotencyKey: idempotencyKey,
    );
    invalidateDrafts?.call();
    return bill;
  }
}
