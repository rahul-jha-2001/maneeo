import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart' as quantity;
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/domain/sale_decision.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:uuid/uuid.dart';

final class BillingController {
  BillingController({
    required this.billingRepository,
    required this.productRepository,
    this.invalidateDrafts,
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final BillingRepository billingRepository;
  final ProductRepository productRepository;
  final void Function()? invalidateDrafts;
  final Uuid _uuid;

  Future<Bill> createDraft({String? idempotencyKey}) async {
    final draft = await billingRepository.createDraft(
      idempotencyKey: idempotencyKey ?? _uuid.v4(),
    );
    invalidateDrafts?.call();
    return draft;
  }

  Future<BarcodeResolution> resolveBarcode(String barcode) {
    return productRepository.resolveBarcode(barcode);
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
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final decision = decideSale(product);
    return switch (decision) {
      DirectAdd(:final option, :final baseQuantity) => () async {
        final version =
            billVersion ??
            (await billingRepository.getById(billId))?.version ??
            1;
        final bill = await billingRepository.addLine(
          AddBillLine(
            billId: billId,
            product: product,
            sellingOption: option,
            baseQuantity: baseQuantity,
          ),
          billVersion: version,
          idempotencyKey: idempotencyKey ?? _uuid.v4(),
        );
        invalidateDrafts?.call();
        return bill;
      }(),
      NeedsSheet() => throw const ValidationException(
        'Product requires quantity selection',
      ),
      NoActiveOption() => throw const ValidationException(
        'Product has no active selling options',
      ),
      InvalidScannedOption() => throw const ValidationException(
        'Invalid selling option',
      ),
    };
  }

  Future<Bill> addProduct({
    required String billId,
    required Product product,
    required SellingOption sellingOption,
    required String quantityInput,
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final baseQuantity = parseBaseQuantity(sellingOption, quantityInput);
    final version =
        billVersion ?? (await billingRepository.getById(billId))?.version ?? 1;
    final bill = await billingRepository.addLine(
      AddBillLine(
        billId: billId,
        product: product,
        sellingOption: sellingOption,
        baseQuantity: baseQuantity,
      ),
      billVersion: version,
      idempotencyKey: idempotencyKey ?? _uuid.v4(),
    );
    invalidateDrafts?.call();
    return bill;
  }

  Future<Bill> updateLineQuantity({
    required String billId,
    required String lineId,
    required int baseQuantity,
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final version =
        billVersion ?? (await billingRepository.getById(billId))?.version ?? 1;
    final bill = await billingRepository.updateLineQuantity(
      billId: billId,
      billVersion: version,
      lineId: lineId,
      baseQuantity: baseQuantity,
      idempotencyKey: idempotencyKey ?? _uuid.v4(),
    );
    invalidateDrafts?.call();
    return bill;
  }

  Future<Bill> incrementLine(
    BillLine line, {
    int? billVersion,
    String? idempotencyKey,
  }) {
    final step = line.baseUnitsPerInputUnit > 0
        ? line.baseUnitsPerInputUnit
        : 1;
    return updateLineQuantity(
      billId: line.billId,
      billVersion: billVersion,
      lineId: line.id,
      baseQuantity: line.baseQuantity + step,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Bill> decrementLine(
    BillLine line, {
    int? billVersion,
    String? idempotencyKey,
  }) {
    final step = line.baseUnitsPerInputUnit > 0
        ? line.baseUnitsPerInputUnit
        : 1;
    final newQuantity = line.baseQuantity - step;
    if (newQuantity <= 0) {
      return removeLine(
        billId: line.billId,
        billVersion: billVersion,
        lineId: line.id,
        idempotencyKey: idempotencyKey,
      );
    }
    return updateLineQuantity(
      billId: line.billId,
      billVersion: billVersion,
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

  Future<Bill> removeLine({
    required String billId,
    required String lineId,
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final version =
        billVersion ?? (await billingRepository.getById(billId))?.version ?? 1;
    final bill = await billingRepository.removeLine(
      billId: billId,
      billVersion: version,
      lineId: lineId,
      idempotencyKey: idempotencyKey ?? _uuid.v4(),
    );
    invalidateDrafts?.call();
    return bill;
  }

  Future<Bill> checkout({
    required String billId,
    required CheckoutRequest request,
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final version =
        billVersion ?? (await billingRepository.getById(billId))?.version ?? 1;
    final bill = await billingRepository.checkout(
      billId: billId,
      billVersion: version,
      request: request,
      idempotencyKey: idempotencyKey ?? _uuid.v4(),
    );
    invalidateDrafts?.call();
    return bill;
  }

  Future<Bill> cancelDraft(
    String billId, {
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final version =
        billVersion ?? (await billingRepository.getById(billId))?.version ?? 1;
    final bill = await billingRepository.cancelDraft(
      billId: billId,
      billVersion: version,
      idempotencyKey: idempotencyKey ?? _uuid.v4(),
    );
    invalidateDrafts?.call();
    return bill;
  }
}
