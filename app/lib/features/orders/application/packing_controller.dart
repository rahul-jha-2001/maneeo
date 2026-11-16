import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/orders/application/order_detail_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/suggestions/application/suggestion_providers.dart';

enum LineCheck { pending, confirmed, unavailable }

/// How many photo suggestions count as "this is the item".
const _photoTopCount = 3;

class PackLineState {
  const PackLineState({
    required this.line,
    this.check = LineCheck.pending,
    this.packedBaseQuantity = 0,
    this.confirmedBy,
  });

  final OrderLine line;
  final LineCheck check;
  final int packedBaseQuantity;

  /// "scan" | "photo" | "manual"; null while pending or unavailable.
  final String? confirmedBy;

  PackLineState _copy({
    LineCheck? check,
    int? packedBaseQuantity,
    String? confirmedBy,
    bool clearConfirmedBy = false,
  }) => PackLineState(
    line: line,
    check: check ?? this.check,
    packedBaseQuantity: packedBaseQuantity ?? this.packedBaseQuantity,
    confirmedBy: clearConfirmedBy ? null : (confirmedBy ?? this.confirmedBy),
  );
}

/// Barcode to product id in the local catalogue; null when unknown.
typedef PackBarcodeLookup = Future<String?> Function(String barcode);

/// Product ids of the best photo matches, best first.
typedef PackPhotoMatcher = Future<List<String>> Function(Uint8List jpeg);

final packBarcodeLookupProvider = Provider<PackBarcodeLookup>((ref) {
  final reader = ref.watch(billingCatalogReaderProvider);
  return (barcode) async {
    final resolution = await reader.resolveBarcode(barcode);
    return resolution is StoreAssignmentResolution
        ? resolution.product.id
        : null;
  };
});

final packPhotoMatchProvider = Provider<PackPhotoMatcher>((ref) {
  final repo = ref.watch(productMatchRepositoryProvider);
  return (jpeg) async =>
      (await repo.match(jpeg)).map((s) => s.productId).toList();
});

/// Working state of packing one order, one entry per line.
class PackingController extends Notifier<List<PackLineState>> {
  PackingController(this.orderId);

  final String orderId;

  @override
  List<PackLineState> build() {
    final order = ref.read(orderDetailControllerProvider(orderId)).order;
    return [
      for (final line in order?.lines ?? const <OrderLine>[])
        PackLineState(line: line),
    ];
  }

  void _update(String lineId, PackLineState Function(PackLineState) change) {
    state = [for (final s in state) s.line.id == lineId ? change(s) : s];
  }

  void confirmManual(String lineId) => _confirm(lineId, 'manual');

  void _confirm(String lineId, String by) => _update(
    lineId,
    (s) => s._copy(
      check: LineCheck.confirmed,
      packedBaseQuantity: s.line.baseQuantity,
      confirmedBy: by,
    ),
  );

  PackLineState? _pendingFor(String productId) {
    for (final s in state) {
      if (s.check == LineCheck.pending && s.line.productId == productId) {
        return s;
      }
    }
    return null;
  }

  Future<bool> confirmByBarcode(String barcode) async {
    final productId = await ref.read(packBarcodeLookupProvider)(barcode);
    if (productId == null) return false;
    final match = _pendingFor(productId);
    if (match == null) return false;
    _confirm(match.line.id, 'scan');
    return true;
  }

  Future<bool> confirmByPhoto(Uint8List jpeg) async {
    final ids = await ref.read(packPhotoMatchProvider)(jpeg);
    for (final id in ids.take(_photoTopCount)) {
      final match = _pendingFor(id);
      if (match != null) {
        _confirm(match.line.id, 'photo');
        return true;
      }
    }
    return false;
  }

  void setPackedQuantity(String lineId, int baseQuantity) =>
      _update(lineId, (s) {
        final line = s.line;
        final int value;
        if (line.isMeasured) {
          value = baseQuantity < 0 ? 0 : baseQuantity;
        } else {
          final pack = line.baseUnitsPerInputUnit > 0
              ? line.baseUnitsPerInputUnit
              : 1;
          final capped = baseQuantity.clamp(0, line.baseQuantity);
          value = capped - capped % pack;
        }
        return s._copy(packedBaseQuantity: value);
      });

  void markUnavailable(String lineId) => _update(
    lineId,
    (s) => s._copy(
      check: LineCheck.unavailable,
      packedBaseQuantity: 0,
      clearConfirmedBy: true,
    ),
  );

  void resetLine(String lineId) => _update(
    lineId,
    (s) => s._copy(
      check: LineCheck.pending,
      packedBaseQuantity: 0,
      clearConfirmedBy: true,
    ),
  );

  bool get _allChecked => state.every((s) => s.check != LineCheck.pending);

  /// Every line is checked and none has anything packed: the server refuses
  /// this (`nothing_packed`); the order should be cancelled instead.
  bool get allMissed =>
      state.isNotEmpty &&
      _allChecked &&
      state.every((s) => s.packedBaseQuantity == 0);

  bool get canSubmit => state.isNotEmpty && _allChecked && !allMissed;

  List<PackLineInput> toInputs() => [
    for (final s in state)
      PackLineInput(
        orderLineId: s.line.id,
        packedBaseQuantity: s.packedBaseQuantity,
        confirmedBy: s.confirmedBy,
      ),
  ];
}

final packingControllerProvider =
    NotifierProvider.family<PackingController, List<PackLineState>, String>(
      PackingController.new,
    );
