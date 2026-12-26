import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/orders/application/order_detail_controller.dart';
import 'package:maneeo/features/orders/application/packing_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';

import '../order_fixtures.dart';

OrderLine line(
  String id,
  String productId, {
  String kind = 'fixed',
  int base = 2000,
  int perUnit = 1000,
}) => OrderLine(
  id: id,
  productId: productId,
  productName: 'P$productId',
  sellingOptionId: 'so-$id',
  sellingOptionLabel: kind == 'measured' ? 'kg' : '1 kg',
  sellingOptionKind: kind,
  productBaseUnit: 'g',
  baseUnitsPerInputUnit: perUnit,
  baseQuantity: base,
  unitPricePaise: 2500,
  pricedBaseQuantity: 1000,
  lineTotalPaise: 5000,
  packedBaseQuantity: null,
  confirmedBy: null,
  availableBaseQuantity: 10000,
);

void main() {
  late DetailFakeRepository repo;
  late ProviderContainer container;
  late List<String> photoMatches;

  Future<void> setUpOrder(List<OrderLine> lines) async {
    repo = DetailFakeRepository()
      ..order = makeOrder(status: OrderStatus.accepted, lines: lines);
    photoMatches = [];
    container = ProviderContainer(
      overrides: [
        ordersRepositoryProvider.overrideWithValue(repo),
        packBarcodeLookupProvider.overrideWithValue(
          (code) async => {'111': 'p1', '222': 'p2'}[code],
        ),
        packPhotoMatchProvider.overrideWithValue(
          (Uint8List jpeg) async => photoMatches,
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(orderDetailControllerProvider('o1').notifier).load();
  }

  PackingController controller() =>
      container.read(packingControllerProvider('o1').notifier);
  List<PackLineState> state() =>
      container.read(packingControllerProvider('o1'));

  test('manual confirm uses the ordered amount', () async {
    await setUpOrder([line('l1', 'p1')]);
    controller().confirmManual('l1');
    expect(state().single.check, LineCheck.confirmed);
    expect(state().single.packedBaseQuantity, 2000);
    expect(state().single.confirmedBy, 'manual');
  });

  test('a matching barcode confirms that line by scan', () async {
    await setUpOrder([line('l1', 'p1'), line('l2', 'p2')]);
    expect(await controller().confirmByBarcode('222'), isTrue);
    expect(state()[1].check, LineCheck.confirmed);
    expect(state()[1].confirmedBy, 'scan');
    expect(state()[0].check, LineCheck.pending);
  });

  test('a barcode of another product confirms nothing', () async {
    await setUpOrder([line('l1', 'p1')]);
    expect(await controller().confirmByBarcode('222'), isFalse);
    expect(await controller().confirmByBarcode('999'), isFalse);
    expect(state().single.check, LineCheck.pending);
  });

  test('photo confirms when the product is in the top three', () async {
    await setUpOrder([line('l1', 'p1')]);
    photoMatches = ['x', 'y', 'z', 'p1'];
    expect(await controller().confirmByPhoto(Uint8List(1)), isFalse);
    expect(state().single.check, LineCheck.pending);
    photoMatches = ['x', 'y', 'p1'];
    expect(await controller().confirmByPhoto(Uint8List(1)), isTrue);
    expect(state().single.confirmedBy, 'photo');
  });

  test('a measured line may be packed heavier than ordered', () async {
    await setUpOrder([line('l1', 'p1', kind: 'measured', base: 1500)]);
    controller().confirmManual('l1');
    controller().setPackedQuantity('l1', 1600);
    expect(state().single.packedBaseQuantity, 1600);
    controller().setPackedQuantity('l1', -5);
    expect(state().single.packedBaseQuantity, 0);
  });

  test('a fixed line cannot exceed the ordered count', () async {
    await setUpOrder([line('l1', 'p1')]);
    controller().confirmManual('l1');
    controller().setPackedQuantity('l1', 3000);
    expect(state().single.packedBaseQuantity, 2000);
    controller().setPackedQuantity('l1', 1000);
    expect(state().single.packedBaseQuantity, 1000);
    controller().setPackedQuantity('l1', 1400);
    expect(state().single.packedBaseQuantity, 1000);
  });

  test('unavailable packs zero; with another packed line it submits', () async {
    await setUpOrder([line('l1', 'p1'), line('l2', 'p2')]);
    controller().confirmManual('l2');
    controller().markUnavailable('l1');
    expect(state().first.check, LineCheck.unavailable);
    expect(state().first.packedBaseQuantity, 0);
    expect(state().first.confirmedBy, isNull);
    expect(controller().canSubmit, isTrue);
    final input = controller().toInputs().first;
    expect(input.orderLineId, 'l1');
    expect(input.packedBaseQuantity, 0);
    expect(input.confirmedBy, isNull);
  });

  test('every line unavailable cannot be submitted', () async {
    await setUpOrder([line('l1', 'p1'), line('l2', 'p2')]);
    controller().markUnavailable('l1');
    controller().markUnavailable('l2');
    expect(controller().allMissed, isTrue);
    expect(controller().canSubmit, isFalse);
  });

  test('changing an unavailable line restores it to the checklist', () async {
    await setUpOrder([line('l1', 'p1'), line('l2', 'p2')]);
    controller().confirmManual('l1');
    controller().markUnavailable('l2');
    expect(controller().canSubmit, isTrue);

    controller().resetLine('l2');
    expect(state()[1].check, LineCheck.pending);
    expect(state()[1].packedBaseQuantity, 0);
    expect(state()[1].confirmedBy, isNull);
    expect(controller().canSubmit, isFalse);

    controller().confirmManual('l2');
    expect(controller().canSubmit, isTrue);
  });

  test('canSubmit is false while any line is pending', () async {
    await setUpOrder([line('l1', 'p1'), line('l2', 'p2')]);
    controller().confirmManual('l1');
    expect(controller().canSubmit, isFalse);
    controller().confirmManual('l2');
    expect(controller().canSubmit, isTrue);
  });

  test(
    'lines sharing a product are confirmed one per scan, in order',
    () async {
      await setUpOrder([line('l1', 'p1'), line('l2', 'p1')]);
      expect(await controller().confirmByBarcode('111'), isTrue);
      expect(state()[0].check, LineCheck.confirmed);
      expect(state()[1].check, LineCheck.pending);
      expect(await controller().confirmByBarcode('111'), isTrue);
      expect(state()[1].check, LineCheck.confirmed);
      expect(await controller().confirmByBarcode('111'), isFalse);
    },
  );

  test('a confirmed line is never re-confirmed by a scan', () async {
    await setUpOrder([line('l1', 'p1', kind: 'measured', base: 1500)]);
    expect(await controller().confirmByBarcode('111'), isTrue);
    controller().setPackedQuantity('l1', 1600);
    expect(await controller().confirmByBarcode('111'), isFalse);
    expect(state().single.packedBaseQuantity, 1600);
    expect(state().single.confirmedBy, 'scan');
  });
}
