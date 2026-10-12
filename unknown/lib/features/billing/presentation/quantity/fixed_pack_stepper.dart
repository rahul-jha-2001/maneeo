import 'package:flutter/material.dart';
import 'package:unknown/features/billing/presentation/quantity_sheet.dart';
import 'package:unknown/features/inventory/domain/product.dart';

class FixedPackStepper extends StatefulWidget {
  const FixedPackStepper({
    required this.option,
    this.initialBaseQuantity,
    required this.onChanged,
    super.key,
  });

  final SellingOption option;
  final int? initialBaseQuantity;
  final ValueChanged<int> onChanged;

  @override
  State<FixedPackStepper> createState() => _FixedPackStepperState();
}

class _FixedPackStepperState extends State<FixedPackStepper> {
  late int _packCount;

  @override
  void initState() {
    super.initState();
    _initPackCount();
  }

  void _initPackCount() {
    final initial = widget.initialBaseQuantity;
    final mult = widget.option.baseUnitsPerInputUnit;
    if (initial != null && initial > 0 && mult > 0 && initial % mult == 0) {
      _packCount = initial ~/ mult;
    } else {
      _packCount = 1;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onChanged(_packCount * widget.option.baseUnitsPerInputUnit);
      }
    });
  }

  @override
  void didUpdateWidget(FixedPackStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.option.id != widget.option.id) {
      _initPackCount();
    }
  }

  void _decrement() {
    if (_packCount > 1) {
      setState(() => _packCount--);
      widget.onChanged(_packCount * widget.option.baseUnitsPerInputUnit);
    }
  }

  void _increment() {
    setState(() => _packCount++);
    widget.onChanged(_packCount * widget.option.baseUnitsPerInputUnit);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              widget.option.label,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filledTonal(
                key: quantityDecrementKey,
                onPressed: _packCount > 1 ? _decrement : null,
                icon: const Icon(Icons.remove),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  '$_packCount',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton.filledTonal(
                key: quantityIncrementKey,
                onPressed: _increment,
                icon: const Icon(Icons.add),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
