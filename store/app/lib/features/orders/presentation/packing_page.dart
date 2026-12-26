import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/inventory/presentation/barcode_capture_page.dart';
import 'package:maneeo/features/orders/application/order_detail_controller.dart';
import 'package:maneeo/features/orders/application/packing_controller.dart';
import 'package:maneeo/features/orders/domain/order.dart';
import 'package:maneeo/features/orders/domain/order_actions.dart';
import 'package:maneeo/features/orders/presentation/order_labels.dart';
import 'package:maneeo/features/suggestions/application/suggestion_providers.dart';

ValueKey<String> packConfirmKey(String lineId) =>
    ValueKey('pack-confirm-$lineId');
ValueKey<String> packUnavailableKey(String lineId) =>
    ValueKey('pack-unavailable-$lineId');
ValueKey<String> packWeightEditKey(String lineId) =>
    ValueKey('pack-weight-edit-$lineId');
ValueKey<String> packLessKey(String lineId) => ValueKey('pack-less-$lineId');
ValueKey<String> packMoreKey(String lineId) => ValueKey('pack-more-$lineId');
const packScanKey = ValueKey('pack-scan');
const packPhotoKey = ValueKey('pack-photo');
const packSubmitKey = ValueKey('pack-submit');
const packWeightFieldKey = ValueKey('pack-weight-field');
const packWeightSaveKey = ValueKey('pack-weight-save');
const packProgressKey = ValueKey('pack-progress');
ValueKey<String> packChangeKey(String lineId) =>
    ValueKey('pack-change-$lineId');
const _packingMaxWidth = 720.0;

/// Check an accepted order's lines off by scan, photo or hand, then submit.
class PackingPage extends ConsumerStatefulWidget {
  const PackingPage({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<PackingPage> createState() => _PackingPageState();
}

class _PackingPageState extends ConsumerState<PackingPage> {
  PackingController get _packing =>
      ref.read(packingControllerProvider(widget.orderId).notifier);

  static bool _sameIds(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Set<String> _pendingIds() => {
    for (final s in ref.read(packingControllerProvider(widget.orderId)))
      if (s.check == LineCheck.pending) s.line.id,
  };

  void _noMatch() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.ordersPackNoMatch)));
  }

  /// Runs [confirm]; when it matched, asks the weight of a measured line.
  Future<void> _afterMatch(Future<bool> Function() confirm) async {
    final before = _pendingIds();
    final matched = await confirm();
    if (!mounted) return;
    if (!matched) return _noMatch();
    final state = ref.read(packingControllerProvider(widget.orderId));
    for (final s in state) {
      if (before.contains(s.line.id) &&
          s.check == LineCheck.confirmed &&
          s.line.isMeasured) {
        await _askWeight(s, resetOnCancel: true);
      }
    }
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeCapturePage()),
    );
    if (code == null) return;
    await _afterMatch(() => _packing.confirmByBarcode(code));
  }

  Future<void> _photo() async {
    try {
      final still = await ref.read(stillCaptureProvider).capture();
      if (!mounted) return;
      if (still == null) return _photoFailed();
      final cropped = await ref.read(objectCropperProvider).crop(still);
      if (!mounted) return;
      await _afterMatch(() => _packing.confirmByPhoto(cropped));
    } on Object {
      _photoFailed();
    }
  }

  void _photoFailed() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.ordersPackFailed)));
  }

  Future<void> _confirmManual(PackLineState s) async {
    _packing.confirmManual(s.line.id);
    if (s.line.isMeasured) await _askWeight(s, resetOnCancel: true);
  }

  Future<void> _askWeight(PackLineState s, {bool resetOnCancel = false}) async {
    final line = s.line;
    final entered = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _WeightSheet(
        line: line,
        initialBaseQuantity: s.check == LineCheck.confirmed
            ? s.packedBaseQuantity
            : line.baseQuantity,
      ),
    );
    if (!mounted) return;
    if (entered != null) {
      _packing.setPackedQuantity(line.id, entered);
    } else if (resetOnCancel) {
      _packing.resetLine(line.id);
    }
  }

  Future<void> _submit() async {
    final detail = ref.read(orderDetailControllerProvider(widget.orderId));
    if (detail.order == null) return;
    final controller = ref.read(
      orderDetailControllerProvider(widget.orderId).notifier,
    );
    await controller.run(OrderAction.pack, lines: _packing.toInputs());
    if (!mounted) return;
    final after = ref.read(orderDetailControllerProvider(widget.orderId));
    if (after.error == null && after.order?.status == OrderStatus.packed) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(orderDetailControllerProvider(widget.orderId), (prev, next) {
      final messenger = ScaffoldMessenger.of(context);
      if (next.notice != null && next.notice != prev?.notice) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.ordersChangedReload)),
        );
      } else if (next.error != null && !identical(next.error, prev?.error)) {
        messenger.showSnackBar(
          SnackBar(content: Text(orderActionErrorText(l10n, next.error!))),
        );
      }
      final order = next.order;
      if (order == null || next.busy) return;
      if (order.status != OrderStatus.accepted) {
        // Moved on (cancelled, packed elsewhere): nothing left to pack here.
        if (order.status != OrderStatus.packed) {
          Navigator.of(context).maybePop();
        }
        return;
      }
      final seeded = ref
          .read(packingControllerProvider(widget.orderId))
          .map((s) => s.line.id)
          .toList();
      if (!_sameIds(seeded, order.lines.map((l) => l.id).toList())) {
        ref.invalidate(packingControllerProvider(widget.orderId));
      }
    });
    final lines = ref.watch(packingControllerProvider(widget.orderId));
    final busy = ref.watch(
      orderDetailControllerProvider(widget.orderId).select((s) => s.busy),
    );
    final canSubmit = _packing.canSubmit && !busy;
    final checked = lines.where((s) => s.check != LineCheck.pending).length;
    final order = ref.watch(
      orderDetailControllerProvider(widget.orderId).select((s) => s.order),
    );
    return Scaffold(
      appBar: AppBar(title: Text(l10n.ordersPackTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _packingMaxWidth),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (order != null)
                      Text(
                        l10n.ordersNumber(order.number),
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.ordersPackProgress(checked, lines.length),
                      key: packProgressKey,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: lines.isEmpty ? 0 : checked / lines.length,
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: packScanKey,
                            onPressed: busy ? null : _scan,
                            icon: const Icon(Icons.qr_code_scanner),
                            label: Text(l10n.ordersPackScan),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            key: packPhotoKey,
                            onPressed: busy ? null : _photo,
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: Text(l10n.ordersPackPhoto),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  children: [
                    for (final s in lines)
                      _PackLineCard(
                        state: s,
                        onConfirm: () => _confirmManual(s),
                        onUnavailable: () =>
                            _packing.markUnavailable(s.line.id),
                        onChange: () => _packing.resetLine(s.line.id),
                        onEditWeight: () => _askWeight(s),
                        onQuantity: (q) =>
                            _packing.setPackedQuantity(s.line.id, q),
                      ),
                  ],
                ),
              ),
              if (_packing.allMissed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    l10n.ordersPackNothingToPack,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: packSubmitKey,
                      onPressed: canSubmit ? _submit : null,
                      child: Text(l10n.ordersPackDone),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PackLineCard extends StatelessWidget {
  const _PackLineCard({
    required this.state,
    required this.onConfirm,
    required this.onUnavailable,
    required this.onChange,
    required this.onEditWeight,
    required this.onQuantity,
  });

  final PackLineState state;
  final VoidCallback onConfirm;
  final VoidCallback onUnavailable;
  final VoidCallback onChange;
  final VoidCallback onEditWeight;
  final ValueChanged<int> onQuantity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final line = state.line;
    String qty(int base) => formatQuantity(
      baseQuantity: base,
      baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
    );
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.mutedInk,
    );
    final pack = line.baseUnitsPerInputUnit > 0
        ? line.baseUnitsPerInputUnit
        : 1;

    final Widget footer = switch (state.check) {
      LineCheck.pending => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          FilledButton.tonal(
            key: packConfirmKey(line.id),
            onPressed: onConfirm,
            child: Text(l10n.ordersPackConfirm),
          ),
          TextButton(
            key: packUnavailableKey(line.id),
            onPressed: onUnavailable,
            child: Text(l10n.ordersPackUnavailable),
          ),
        ],
      ),
      LineCheck.unavailable => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: packChangeKey(line.id),
          onPressed: onChange,
          icon: const Icon(Icons.undo, size: 18),
          label: Text(l10n.ordersPackChange),
        ),
      ),
      LineCheck.confirmed when line.isMeasured => Row(
        children: [
          Text(l10n.ordersLinePacked(qty(state.packedBaseQuantity))),
          IconButton(
            key: packWeightEditKey(line.id),
            icon: const Icon(Icons.edit_outlined),
            tooltip: l10n.ordersPackChangeWeight,
            onPressed: onEditWeight,
          ),
        ],
      ),
      LineCheck.confirmed => Row(
        children: [
          IconButton(
            key: packLessKey(line.id),
            icon: const Icon(Icons.remove_circle_outline),
            tooltip: '${l10n.inventoryDecrease} · ${line.productName}',
            onPressed: state.packedBaseQuantity > 0
                ? () => onQuantity(state.packedBaseQuantity - pack)
                : null,
          ),
          Text(l10n.ordersLinePacked(qty(state.packedBaseQuantity))),
          IconButton(
            key: packMoreKey(line.id),
            icon: const Icon(Icons.add_circle_outline),
            tooltip: '${l10n.inventoryIncrease} · ${line.productName}',
            onPressed: state.packedBaseQuantity + pack <= line.baseQuantity
                ? () => onQuantity(state.packedBaseQuantity + pack)
                : null,
          ),
        ],
      ),
    };

    final checked = state.check == LineCheck.confirmed;
    final unavailable = state.check == LineCheck.unavailable;
    final statusColor = checked
        ? AppColors.action
        : unavailable
        ? AppColors.warning
        : AppColors.mutedInk;
    final statusBackground = checked
        ? AppColors.actionContainer
        : unavailable
        ? AppColors.warningContainer
        : AppColors.raised;
    final statusText = checked
        ? l10n.ordersPackChecked
        : unavailable
        ? l10n.ordersPackUnavailableChip
        : l10n.ordersPackPending;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineSoft),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: statusBackground,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    checked
                        ? Icons.check
                        : unavailable
                        ? Icons.remove
                        : Icons.circle_outlined,
                    color: statusColor,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.productName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.ordersPackOrdered(
                          l10n.ordersLineQuantity(
                            qty(line.baseQuantity),
                            line.sellingOptionLabel,
                          ),
                        ),
                        style: muted,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  statusText,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            if (state.check != LineCheck.unavailable) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 8),
            ] else
              const SizedBox(height: 4),
            footer,
          ],
        ),
      ),
    );
  }
}

/// Asks the packed amount of a measured line, prefilled with the ordered one.
class _WeightSheet extends StatefulWidget {
  const _WeightSheet({required this.line, required this.initialBaseQuantity});

  final OrderLine line;
  final int initialBaseQuantity;

  @override
  State<_WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends State<_WeightSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: formatQuantity(
        baseQuantity: widget.initialBaseQuantity,
        baseUnitsPerInputUnit: widget.line.baseUnitsPerInputUnit,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? _parsed() {
    final text = _controller.text.trim();
    if (text.isEmpty) return null;
    if (RegExp(r'^0+(\.0+)?$').hasMatch(text)) return 0;
    try {
      return parseBaseQuantity(
        input: text,
        baseUnitsPerInputUnit: widget.line.baseUnitsPerInputUnit,
      );
    } on ArgumentError {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final value = _parsed();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          20,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${l10n.ordersPackWeightTitle} · ${widget.line.productName}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.ordersPackOrdered(
                formatQuantity(
                  baseQuantity: widget.line.baseQuantity,
                  baseUnitsPerInputUnit: widget.line.baseUnitsPerInputUnit,
                ),
              ),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.mutedInk),
            ),
            const SizedBox(height: 16),
            TextField(
              key: packWeightFieldKey,
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: l10n.ordersPackWeightTitle,
                hintText: l10n.ordersPackWeightHint(
                  widget.line.sellingOptionLabel,
                ),
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.ordersDialogCancel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: packWeightSaveKey,
                    onPressed: value == null
                        ? null
                        : () => Navigator.of(context).pop(value),
                    child: Text(l10n.ordersPackWeightSave),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
