import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';

const unknownBarcodeCreateKey = ValueKey('unknown-barcode-create');
const unknownBarcodeAssignKey = ValueKey('unknown-barcode-assign');
const unknownBarcodeSearchKey = ValueKey('unknown-barcode-search');
const unknownBarcodeRetryKey = ValueKey('unknown-barcode-retry');
const unknownBarcodeAskOwnerKey = ValueKey('unknown-barcode-ask-owner');

class UnknownBarcodeSheet extends StatelessWidget {
  const UnknownBarcodeSheet({
    required this.barcode,
    required this.hasCatalogWrite,
    this.suggestion,
    required this.onCreateProduct,
    required this.onAssignBarcode,
    required this.onSearchItem,
    required this.onScanAgain,
    this.catalogActionsEnabled = false,
    super.key,
  });

  final String barcode;
  final bool hasCatalogWrite;
  final CatalogSuggestion? suggestion;
  final VoidCallback onCreateProduct;
  final VoidCallback onAssignBarcode;
  final VoidCallback onSearchItem;
  final VoidCallback onScanAgain;

  /// Create / assign / ask-owner actions are switched off for now: an unknown
  /// barcode only offers Search Item and Scan Again. Flip the default to bring
  /// the catalogue actions back.
  final bool catalogActionsEnabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSuggestion = suggestion != null;

    return SafeArea(
      child: SingleChildScrollView(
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
                    color: isSuggestion
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.errorContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isSuggestion ? Icons.auto_awesome : Icons.qr_code_scanner,
                    color: isSuggestion
                        ? theme.colorScheme.onPrimaryContainer
                        : theme.colorScheme.onErrorContainer,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSuggestion
                            ? context.l10n.billingUnknownNotInShop
                            : context.l10n.billingUnknownTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.billingUnknownBarcodeLine(barcode),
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
            if (isSuggestion) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            context.l10n.billingUnknownCatalogBadge,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      suggestion!.suggestedName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (suggestion!.brand case final brand?
                        when brand.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.billingUnknownBrand(brand),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          context.l10n.billingUnknownSource(suggestion!.source),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          context.l10n.billingUnknownConfidence(
                            _confidenceLabel(context, suggestion!.confidence),
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (suggestion!.lastVerifiedAt case final verifiedAt?)
                          Text(
                            context.l10n.billingUnknownVerified(
                              _formatDate(verifiedAt),
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else ...[
              Text(
                context.l10n.billingUnknownNotLinked,
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 24),
            if (catalogActionsEnabled && hasCatalogWrite) ...[
              FilledButton.icon(
                key: unknownBarcodeCreateKey,
                onPressed: () {
                  Navigator.of(context).pop();
                  onCreateProduct();
                },
                icon: const Icon(Icons.add_box_outlined),
                label: Text(
                  isSuggestion
                      ? context.l10n.billingUnknownAddSuggested(
                          suggestion!.suggestedName,
                        )
                      : context.l10n.billingUnknownCreateProduct,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: unknownBarcodeAssignKey,
                onPressed: () {
                  Navigator.of(context).pop();
                  onAssignBarcode();
                },
                icon: const Icon(Icons.link),
                label: Text(context.l10n.billingUnknownAssignProduct),
              ),
            ] else if (catalogActionsEnabled) ...[
              OutlinedButton.icon(
                key: unknownBarcodeAskOwnerKey,
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(context.l10n.billingUnknownAskOwnerMessage),
                    ),
                  );
                },
                icon: const Icon(Icons.lock_outline),
                label: Text(context.l10n.billingUnknownAskOwner),
              ),
            ],
            if (catalogActionsEnabled) const SizedBox(height: 10),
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
                    label: Text(context.l10n.billingUnknownSearchItem),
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
                    label: Text(context.l10n.billingUnknownScanAgain),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _confidenceLabel(
    BuildContext context,
    CatalogConfidence confidence,
  ) => switch (confidence) {
    CatalogConfidence.high => context.l10n.billingConfidenceHigh,
    CatalogConfidence.medium => context.l10n.billingConfidenceMedium,
    CatalogConfidence.low => context.l10n.billingConfidenceLow,
  };

  static String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
