import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/product_form_mapper.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';

void main() {
  group('productFormStateToInput', () {
    test('allows new product identity without CP or SP and carries HSN', () {
      final state = ProductFormState.blank().copyWith(
        name: 'Paracetamol',
        barcode: '890100000001',
        hsnCode: '30049099',
      );

      final input = productFormStateToInput(state);

      expect(input.costPrice, isEmpty);
      expect(input.costBasisBaseQuantity, isNull);
      expect(input.defaultSellingPrice, '0');
      expect(input.hsnCode, '30049099');
      expect(input.sellingOptions.single.price, isEmpty);
    });

    test('maps item product with primary option and no packs', () {
      final state = ProductFormState(
        name: 'Classic Soap',
        barcode: '8901234',
        category: 'Personal Care',
        selectedImagePath: '/path/to/soap.jpg',
        catalogEntryId: 'cat-1',
        baseUnit: BaseUnit.piece,
        saleMode: DefaultSaleMode.item,
        defaultOptionId: 'opt-soap',
        priceBasis: const QuantityEntry(amount: '1', unit: QuantityUnit.item),
        defaultPack: null,
        sellingPrice: '25.00',
        costPrice: '',
        costBasisBaseQuantity: null,
        lowStockAlert: null,
        activePacks: const [],
        retiredPacks: const [],
      );

      final input = productFormStateToInput(state);

      expect(input.name, 'Classic Soap');
      expect(input.barcode, '8901234');
      expect(input.category, 'Personal Care');
      expect(input.baseUnit, BaseUnit.piece);
      expect(input.defaultSellingPrice, '25.00');
      expect(input.costPrice, '');
      expect(input.costBasisBaseQuantity, isNull);
      expect(input.lowStockThresholdBaseQuantity, isNull);
      expect(input.catalogEntryId, 'cat-1');
      expect(input.selectedImagePath, '/path/to/soap.jpg');

      expect(input.sellingOptions, hasLength(1));
      final opt = input.sellingOptions.single;
      expect(opt.id, 'opt-soap');
      expect(opt.label, 'piece');
      expect(opt.baseUnitsPerInputUnit, 1);
      expect(opt.pricedBaseQuantity, 1);
      expect(opt.price, '25.00');
      expect(opt.kind, SellingOptionKind.fixed);
      expect(opt.barcode, isNull);
    });

    test('maps loose product sold at ₹60 per 1 kg', () {
      final state = ProductFormState(
        name: 'Basmati Rice',
        barcode: '',
        category: 'Grains',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.gram,
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: 'opt-rice',
        priceBasis: const QuantityEntry(
          amount: '1',
          unit: QuantityUnit.kilogram,
        ),
        defaultPack: null,
        sellingPrice: '60',
        costPrice: '',
        costBasisBaseQuantity: null,
        lowStockAlert: null,
        activePacks: const [],
        retiredPacks: const [],
      );

      final input = productFormStateToInput(state);

      expect(input.baseUnit, BaseUnit.gram);
      expect(input.defaultSellingPrice, '60');
      expect(input.sellingOptions, hasLength(1));
      final opt = input.sellingOptions.single;
      expect(opt.id, 'opt-rice');
      expect(opt.label, 'kg');
      expect(opt.baseUnitsPerInputUnit, 1);
      expect(opt.pricedBaseQuantity, 1000);
      expect(opt.price, '60');
      expect(opt.kind, SellingOptionKind.measured);
    });

    test('maps loose product sold at ₹8 per 100 g', () {
      final state = ProductFormState(
        name: 'Ginger',
        barcode: '',
        category: 'Spices',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.gram,
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: 'opt-ginger',
        priceBasis: const QuantityEntry(amount: '100', unit: QuantityUnit.gram),
        defaultPack: null,
        sellingPrice: '8',
        costPrice: '',
        costBasisBaseQuantity: null,
        lowStockAlert: null,
        activePacks: const [],
        retiredPacks: const [],
      );

      final input = productFormStateToInput(state);

      expect(input.sellingOptions, hasLength(1));
      final opt = input.sellingOptions.single;
      expect(opt.id, 'opt-ginger');
      expect(opt.label, '100 g');
      expect(opt.baseUnitsPerInputUnit, 1);
      expect(opt.pricedBaseQuantity, 100);
      expect(opt.price, '8');
      expect(opt.kind, SellingOptionKind.measured);
    });

    test('maps fixed-pack-only product (500 g pack at ₹45)', () {
      final state = ProductFormState(
        name: 'Tea Leaves',
        barcode: '89011122',
        category: 'Beverages',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.gram,
        saleMode: DefaultSaleMode.fixedPackOnly,
        defaultOptionId: null,
        priceBasis: const QuantityEntry(amount: '500', unit: QuantityUnit.gram),
        defaultPack: const PackEntry(
          id: 'pack-primary',
          name: '500 g carton',
          contains: QuantityEntry(amount: '500', unit: QuantityUnit.gram),
          price: '45',
          barcode: '89011122',
          isActive: true,
        ),
        sellingPrice: '45',
        costPrice: '',
        costBasisBaseQuantity: null,
        lowStockAlert: null,
        activePacks: const [],
        retiredPacks: const [],
      );

      final input = productFormStateToInput(state);

      expect(input.defaultSellingPrice, '45');
      expect(input.sellingOptions, hasLength(1));
      final opt = input.sellingOptions.single;
      expect(opt.id, 'pack-primary');
      expect(opt.label, '500 g carton');
      expect(opt.baseUnitsPerInputUnit, 500);
      expect(opt.pricedBaseQuantity, 500);
      expect(opt.price, '45');
      expect(opt.kind, SellingOptionKind.fixed);
      expect(opt.barcode, '89011122');
    });

    test('preserves active pack IDs and sort order, omits retired packs', () {
      final state = ProductFormState(
        name: 'Atta',
        barcode: '',
        category: 'Flour',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.gram,
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: 'opt-primary',
        priceBasis: const QuantityEntry(
          amount: '1',
          unit: QuantityUnit.kilogram,
        ),
        defaultPack: null,
        sellingPrice: '40',
        costPrice: '',
        costBasisBaseQuantity: null,
        lowStockAlert: null,
        activePacks: const [
          PackEntry(
            id: 'pack-5kg',
            name: '5 kg bag',
            contains: QuantityEntry(amount: '5', unit: QuantityUnit.kilogram),
            price: '190',
            barcode: '890555',
            isActive: true,
          ),
          PackEntry(
            id: 'pack-10kg',
            name: '10 kg sack',
            contains: QuantityEntry(amount: '10', unit: QuantityUnit.kilogram),
            price: '370',
            barcode: null,
            isActive: true,
          ),
        ],
        retiredPacks: const [
          PackEntry(
            id: 'pack-old',
            name: '1 kg packet',
            contains: QuantityEntry(amount: '1', unit: QuantityUnit.kilogram),
            price: '42',
            barcode: null,
            isActive: false,
          ),
        ],
      );

      final input = productFormStateToInput(state);

      expect(input.sellingOptions, hasLength(3));
      expect(input.sellingOptions[0].id, 'opt-primary');
      expect(input.sellingOptions[0].label, 'kg');
      expect(input.sellingOptions[0].kind, SellingOptionKind.measured);

      expect(input.sellingOptions[1].id, 'pack-5kg');
      expect(input.sellingOptions[1].label, '5 kg bag');
      expect(input.sellingOptions[1].baseUnitsPerInputUnit, 5000);
      expect(input.sellingOptions[1].pricedBaseQuantity, 5000);
      expect(input.sellingOptions[1].price, '190');
      expect(input.sellingOptions[1].barcode, '890555');
      expect(input.sellingOptions[1].kind, SellingOptionKind.fixed);

      expect(input.sellingOptions[2].id, 'pack-10kg');
      expect(input.sellingOptions[2].label, '10 kg sack');
      expect(input.sellingOptions[2].baseUnitsPerInputUnit, 10000);
      expect(input.sellingOptions[2].pricedBaseQuantity, 10000);
      expect(input.sellingOptions[2].price, '370');
      expect(input.sellingOptions[2].barcode, isNull);
      expect(input.sellingOptions[2].kind, SellingOptionKind.fixed);
    });

    test('exact low-stock threshold conversion', () {
      final state = ProductFormState(
        name: 'Sugar',
        barcode: '',
        category: '',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.gram,
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: null,
        priceBasis: const QuantityEntry(
          amount: '1',
          unit: QuantityUnit.kilogram,
        ),
        defaultPack: null,
        sellingPrice: '44',
        costPrice: '',
        costBasisBaseQuantity: null,
        lowStockAlert: const QuantityEntry(
          amount: '2.5',
          unit: QuantityUnit.kilogram,
        ),
        activePacks: const [],
        retiredPacks: const [],
      );

      final input = productFormStateToInput(state);
      expect(input.lowStockThresholdBaseQuantity, 2500);
    });

    test('blank cost results in empty string and null cost basis', () {
      final state = ProductFormState(
        name: 'Salt',
        barcode: '',
        category: '',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.gram,
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: null,
        priceBasis: const QuantityEntry(
          amount: '1',
          unit: QuantityUnit.kilogram,
        ),
        defaultPack: null,
        sellingPrice: '20',
        costPrice: '   ',
        costBasisBaseQuantity: null,
        lowStockAlert: null,
        activePacks: const [],
        retiredPacks: const [],
      );

      final input = productFormStateToInput(state);
      expect(input.costPrice, '');
      expect(input.costBasisBaseQuantity, isNull);
    });

    test('entered cost with confirmed basis maps exactly', () {
      final state = ProductFormState(
        name: 'Sunflower Oil',
        barcode: '',
        category: '',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.millilitre,
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: null,
        priceBasis: const QuantityEntry(amount: '1', unit: QuantityUnit.litre),
        defaultPack: null,
        sellingPrice: '150',
        costPrice: '120.50',
        costBasisBaseQuantity: 1000,
        lowStockAlert: null,
        activePacks: const [],
        retiredPacks: const [],
      );

      final input = productFormStateToInput(state);
      expect(input.costPrice, '120.50');
      expect(input.costBasisBaseQuantity, 1000);
    });

    test('legacy or nonblank cost without confirmed basis is rejected with field costBasis', () {
      final state = ProductFormState(
        name: 'Legacy Product',
        barcode: '',
        category: '',
        selectedImagePath: null,
        catalogEntryId: null,
        baseUnit: BaseUnit.gram,
        saleMode: DefaultSaleMode.looseQuantity,
        defaultOptionId: null,
        priceBasis: const QuantityEntry(
          amount: '1',
          unit: QuantityUnit.kilogram,
        ),
        defaultPack: null,
        sellingPrice: '50',
        costPrice: '35',
        costBasisBaseQuantity: null, // Unconfirmed!
        lowStockAlert: null,
        activePacks: const [],
        retiredPacks: const [],
      );

      expect(
        () => productFormStateToInput(state),
        throwsA(
          isA<ValidationException>()
              .having((e) => e.field, 'field', 'costBasis')
              .having(
                (e) => e.message,
                'message',
                contains(
                  'Confirm the quantity this cost applies to before saving',
                ),
              ),
        ),
      );
    });
  });
}
