import 'package:flutter/material.dart';

const changeProductBarcodeKey = ValueKey('change-product-barcode');
const changeBarcodeInputKey = ValueKey('change-barcode-input');
const changeBarcodeScanKey = ValueKey('change-barcode-scan');
const confirmChangeBarcodeKey = ValueKey('confirm-change-barcode');
const clearBarcodeKey = ValueKey('clear-barcode');

/// The outcome of the dialog: a replacement code, or null to remove the
/// barcode. A cancelled dialog returns no [BarcodeChange] at all.
final class BarcodeChange {
  const BarcodeChange(this.code);
  final String? code;
}

/// Replacing or removing a saved barcode is deliberate: nothing changes until
/// the user confirms, and the consequence is stated first.
Future<BarcodeChange?> showChangeBarcodeDialog({
  required BuildContext context,
  required String subjectName,
  required String currentCode,
  Future<String?> Function()? scanBarcode,
}) {
  return showDialog<BarcodeChange>(
    context: context,
    builder: (ctx) => _ChangeBarcodeDialog(
      subjectName: subjectName,
      currentCode: currentCode,
      scanBarcode: scanBarcode,
    ),
  );
}

class _ChangeBarcodeDialog extends StatefulWidget {
  const _ChangeBarcodeDialog({
    required this.subjectName,
    required this.currentCode,
    this.scanBarcode,
  });

  final String subjectName;
  final String currentCode;
  final Future<String?> Function()? scanBarcode;

  @override
  State<_ChangeBarcodeDialog> createState() => _ChangeBarcodeDialogState();
}

class _ChangeBarcodeDialogState extends State<_ChangeBarcodeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _entered => _controller.text.trim();

  bool get _canConfirm => _entered.isNotEmpty && _entered != widget.currentCode;

  Future<void> _scan() async {
    final scanned = await widget.scanBarcode!();
    if (scanned != null && mounted) {
      setState(() => _controller.text = scanned.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      scrollable: true,
      title: const Text('Change barcode'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Current: ${widget.currentCode}'),
          const SizedBox(height: 12),
          TextField(
            key: changeBarcodeInputKey,
            controller: _controller,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'New barcode',
              border: const OutlineInputBorder(),
              suffixIcon: widget.scanBarcode == null
                  ? null
                  : IconButton(
                      key: changeBarcodeScanKey,
                      icon: const Icon(Icons.qr_code_scanner),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      tooltip: 'Scan barcode',
                      onPressed: _scan,
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'The current code will stop identifying "${widget.subjectName}" '
            'and can be given to another product. Past bills are not '
            'changed. This is saved immediately.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: clearBarcodeKey,
          style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
          onPressed: () => Navigator.of(context).pop(const BarcodeChange(null)),
          child: const Text('Remove barcode'),
        ),
        FilledButton(
          key: confirmChangeBarcodeKey,
          onPressed: _canConfirm
              ? () => Navigator.of(context).pop(BarcodeChange(_entered))
              : null,
          child: const Text('Change barcode'),
        ),
      ],
    );
  }
}
