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
  });

  final BillingRepository billingRepository;
  final ProductRepository productRepository;

  Future<Bill> createDraft() => billingRepository.createDraft();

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
  }) {
    return addProduct(
      billId: billId,
      product: product,
      sellingOption: product.sellingOptions.single,
      quantityInput: '1',
    );
  }

  Future<Bill> addProduct({
    required String billId,
    required Product product,
    required SellingOption sellingOption,
    required String quantityInput,
  }) {
    final baseQuantity = parseBaseQuantity(sellingOption, quantityInput);
    return billingRepository.addLine(
      AddBillLine(
        billId: billId,
        product: product,
        sellingOption: sellingOption,
        baseQuantity: baseQuantity,
      ),
    );
  }

  Future<Bill> removeLine(String lineId) {
    return billingRepository.removeLine(lineId);
  }

  Future<Bill> completeBill(String billId) {
    return billingRepository.completeBill(billId);
  }

  Future<Bill> cancelDraft(String billId) {
    return billingRepository.cancelDraft(billId);
  }
}
