import 'package:flutter/material.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/features/inventory/application/quantity_entry.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_form_state.dart';
import 'package:unknown/features/inventory/presentation/product_form/quantity_unit_field.dart';

const packSheetNameKey = ValueKey('option-sheet-name');
const packSheetAmountKey = ValueKey('option-sheet-amount');
const packSheetUnitKey = ValueKey('option-sheet-unit');
const packSheetPriceKey = ValueKey('option-sheet-price');
const packSheetBarcodeKey = ValueKey('pack-sheet-barcode');
const packSheetScanBarcodeKey = ValueKey('pack-sheet-scan-barcode');
const packSheetSaveKey = ValueKey('option-sheet-save');
const packSheetCancelKey = ValueKey('option-sheet-cancel');
const packSheetChangeBarcodeKey = ValueKey('change-pack-barcode');

Future<PackEntry?> showFixedPackSheet({
  required BuildContext context,
  required BaseUnit baseUnit,
  required List<PackEntry> activePacks,
  Set<String> reservedBarcodes = const {},
  PackEntry? existing,
  Future<String?> Function()? scanBarcode,
  Future<String?> Function(PackEntry pack)? changeBarcode,
}) {
  return showModalBottomSheet<PackEntry>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => FixedPackSheet(
      baseUnit: baseUnit,
      activePacks: activePacks,
      reservedBarcodes: reservedBarcodes,
      existing: existing,
      scanBarcode: scanBarcode,
      changeBarcode: changeBarcode,
    ),
  );
}

class FixedPackSheet extends StatefulWidget {
  const FixedPackSheet({
    super.key,
    required this.baseUnit,
    required this.activePacks,
    this.reservedBarcodes = const {},
    this.existing,
    this.scanBarcode,
    this.changeBarcode,
  });

  final BaseUnit baseUnit;
  final List<PackEntry> activePacks;
  final Set<String> reservedBarcodes;
  final PackEntry? existing;
  final Future<String?> Function()? scanBarcode;

  /// Replaces or removes the saved barcode of an existing pack. Returns the
  /// new code ('' when removed) or null when nothing changed.
  final Future<String?> Function(PackEntry pack)? changeBarcode;

  @override
  State<FixedPackSheet> createState() => _FixedPackSheetState();
}

class _FixedPackSheetState extends State<FixedPackSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _barcodeController;

  late QuantityEntry _contains;
  String? _containsError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _priceController = TextEditingController(text: existing?.price ?? '');
    _barcodeController = TextEditingController(text: existing?.barcode ?? '');

    if (existing != null) {
      _contains = existing.contains;
    } else {
      final defaultUnit = switch (widget.baseUnit) {
        BaseUnit.piece => QuantityUnit.item,
        BaseUnit.gram => QuantityUnit.kilogram,
        BaseUnit.millilitre => QuantityUnit.litre,
      };
      _contains = QuantityEntry(
        amount: widget.baseUnit == BaseUnit.piece ? '2' : '1',
        unit: defaultUnit,
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _barcodeController.dispose();
    super.dispose();
  }

  bool get _barcodeLocked =>
      widget.changeBarcode != null &&
      widget.existing?.id != null &&
      (widget.existing?.barcode?.trim().isNotEmpty ?? false);

  Future<void> _handleChangeBarcode() async {
    final existing = widget.existing;
    if (existing == null) return;
    final newCode = await widget.changeBarcode!(existing);
    if (newCode != null && mounted) {
      setState(() => _barcodeController.text = newCode);
    }
  }

  String? _amountValidator(String? value) {
    if (value == null ||
        !RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(value.trim())) {
      return 'Enter an amount like 40 or 40.50';
    }
    return null;
  }

  bool _validateContains() {
    final amountText = _contains.amount.trim();
    if (amountText.isEmpty) {
      setState(() => _containsError = 'Quantity is required');
      return false;
    }

    final int? parsedQty;
    try {
      parsedQty = quantityEntryToBaseQuantity(
        _contains,
        expectedBaseUnit: widget.baseUnit,
        emptyIsNull: false,
      );
    } on ValidationException catch (e) {
      setState(() => _containsError = e.message);
      return false;
    }

    if (parsedQty == null || parsedQty <= 0) {
      setState(() => _containsError = 'Enter a valid positive quantity');
      return false;
    }

    if (widget.baseUnit == BaseUnit.piece) {
      final whole = int.tryParse(amountText);
      if (whole == null || whole < 2) {
        setState(() => _containsError = 'A pack must contain at least 2 items');
        return false;
      }
    }

    setState(() => _containsError = null);
    return true;
  }

  void _onSave() {
    final isFormValid = _formKey.currentState?.validate() == true;
    final isContainsValid = _validateContains();

    if (!isFormValid || !isContainsValid) {
      return;
    }

    final name = _nameController.text.trim();
    final price = _priceController.text.trim();
    final barcodeText = _barcodeController.text.trim();
    final barcode = barcodeText.isEmpty ? null : barcodeText;

    final entry = PackEntry(
      id: widget.existing?.id,
      name: name,
      contains: _contains,
      price: price,
      barcode: barcode,
      isActive: widget.existing?.isActive ?? true,
    );

    Navigator.of(context).pop(entry);
  }

  Future<void> _handleScanBarcode() async {
    final scan = widget.scanBarcode;
    if (scan == null) return;
    final code = await scan();
    if (code != null && mounted) {
      setState(() {
        _barcodeController.text = code;
      });
    }
  }

  String? _buildConsequenceText() {
    final name = _nameController.text.trim();
    final amount = _contains.amount.trim();
    if (name.isEmpty || amount.isEmpty) return null;

    final parsed = num.tryParse(amount);
    if (parsed == null || parsed <= 0) return null;

    final unitStr = switch (_contains.unit) {
      QuantityUnit.item => parsed == 1 ? 'item' : 'items',
      QuantityUnit.kilogram => 'kg',
      QuantityUnit.gram => 'g',
      QuantityUnit.litre => 'litre',
      QuantityUnit.millilitre => 'ml',
    };

    return '1 $name removes $amount $unitStr from stock';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final consequenceText = _buildConsequenceText();

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null
                    ? 'Add pack size or selling option'
                    : 'Edit pack size',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),

              // Pack Name
              TextFormField(
                key: packSheetNameKey,
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Option name',
                  hintText: 'e.g. 5 kg bag, Packet of 10',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return 'Pack name is required';
                  }
                  final isDuplicate = widget.activePacks
                      .where((p) => p.id != widget.existing?.id)
                      .any(
                        (p) =>
                            p.name.trim().toLowerCase() ==
                            trimmed.toLowerCase(),
                      );
                  if (isDuplicate) {
                    return 'A pack with this name already exists';
                  }
                  return null;
                },
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Pack Contained Quantity
              QuantityUnitField(
                textFieldKey: packSheetAmountKey,
                dropdownKey: packSheetUnitKey,
                baseUnit: widget.baseUnit,
                entry: _contains,
                labelText: 'Contains amount',
                errorText: _containsError,
                onChanged: (entry) {
                  setState(() {
                    _contains = entry;
                    _validateContains();
                  });
                },
              ),
              const SizedBox(height: 12),

              // Selling Price
              TextFormField(
                key: packSheetPriceKey,
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Selling price',
                  prefixText: '₹ ',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return 'Selling price is required';
                  }
                  return _amountValidator(trimmed);
                },
              ),
              const SizedBox(height: 12),

              // Barcode (Optional)
              TextFormField(
                key: packSheetBarcodeKey,
                controller: _barcodeController,
                readOnly: _barcodeLocked,
                decoration: InputDecoration(
                  labelText: 'Barcode (optional)',
                  border: const OutlineInputBorder(),
                  suffixIcon: _barcodeLocked
                      ? TextButton(
                          key: packSheetChangeBarcodeKey,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: _handleChangeBarcode,
                          child: const Text('Change'),
                        )
                      : widget.scanBarcode != null
                      ? IconButton(
                          key: packSheetScanBarcodeKey,
                          icon: const Icon(Icons.qr_code_scanner),
                          tooltip: 'Scan barcode',
                          onPressed: _handleScanBarcode,
                        )
                      : null,
                ),
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) return null;
                  final isDuplicate =
                      widget.activePacks
                          .where((p) => p.id != widget.existing?.id)
                          .any(
                            (p) =>
                                p.barcode != null &&
                                p.barcode!.trim() == trimmed,
                          ) ||
                      widget.reservedBarcodes.any(
                        (barcode) => barcode.trim() == trimmed,
                      );
                  if (isDuplicate) {
                    return 'Barcode is already in use';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Consequence copy
              if (consequenceText != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Text(
                    consequenceText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Actions
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    key: packSheetCancelKey,
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    key: packSheetSaveKey,
                    onPressed: _onSave,
                    child: Text(
                      widget.existing == null ? 'Add option' : 'Save option',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
