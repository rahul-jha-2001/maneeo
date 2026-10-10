import 'package:flutter/material.dart';

const unknownBarcodeCreateKey = ValueKey('unknown-barcode-create');
const unknownBarcodeAssignKey = ValueKey('unknown-barcode-assign');
const unknownBarcodeSearchKey = ValueKey('unknown-barcode-search');
const unknownBarcodeRetryKey = ValueKey('unknown-barcode-retry');
const unknownBarcodeAskOwnerKey = ValueKey('unknown-barcode-ask-owner');

class UnknownBarcodeSheet extends StatelessWidget {
  const UnknownBarcodeSheet({
    required this.barcode,
    required this.hasCatalogWrite,
    required this.onCreateProduct,
    required this.onAssignBarcode,
    required this.onSearchItem,
    required this.onScanAgain,
    super.key,
  });

  final String barcode;
  final bool hasCatalogWrite;
  final VoidCallback onCreateProduct;
  final VoidCallback onAssignBarcode;
  final VoidCallback onSearchItem;
  final VoidCallback onScanAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.qr_code_scanner,
                    color: theme.colorScheme.onErrorContainer,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Unknown Barcode',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Barcode: $barcode',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFamily: 'monospace',
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'This barcode is not linked to any product in your catalog.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            if (hasCatalogWrite) ...[
              FilledButton.icon(
                key: unknownBarcodeCreateKey,
                onPressed: () {
                  Navigator.of(context).pop();
                  onCreateProduct();
                },
                icon: const Icon(Icons.add_box_outlined),
                label: const Text('Create New Product'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: unknownBarcodeAssignKey,
                onPressed: () {
                  Navigator.of(context).pop();
                  onAssignBarcode();
                },
                icon: const Icon(Icons.link),
                label: const Text('Assign to Existing Product'),
              ),
            ] else ...[
              OutlinedButton.icon(
                key: unknownBarcodeAskOwnerKey,
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Please ask a store owner to add this product to inventory.',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.lock_outline),
                label: const Text('Ask Store Owner to Add Product'),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    key: unknownBarcodeSearchKey,
                    onPressed: () {
                      Navigator.of(context).pop();
                      onSearchItem();
                    },
                    icon: const Icon(Icons.search),
                    label: const Text('Search Item'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextButton.icon(
                    key: unknownBarcodeRetryKey,
                    onPressed: () {
                      Navigator.of(context).pop();
                      onScanAgain();
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Scan Again'),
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
