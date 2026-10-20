import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/l10n/app_localizations.dart';

enum ProductRemovalChoice { cancel, deactivate, deletePermanently }

/// The first-level removal dialog.
/// Offers:
/// - Cancel
/// - Delete permanently (visually secondary)
/// - Make inactive (emphasized primary action)
Future<ProductRemovalChoice?> showProductRemovalDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<ProductRemovalChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(ctx.l10n.inventoryStopCarryingTitle),
      content: Text(ctx.l10n.inventoryStopCarryingBody(productName)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(ProductRemovalChoice.cancel),
          child: Text(ctx.l10n.inventoryCancel),
        ),
        TextButton(
          key: const ValueKey('delete-permanently-action'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () =>
              Navigator.of(ctx).pop(ProductRemovalChoice.deletePermanently),
          child: Text(ctx.l10n.inventoryDeletePermanently),
        ),
        FilledButton(
          key: const ValueKey('make-inactive-action'),
          onPressed: () =>
              Navigator.of(ctx).pop(ProductRemovalChoice.deactivate),
          child: Text(ctx.l10n.inventoryMakeInactive),
        ),
      ],
    ),
  );
}

/// Second-level confirmation dialog for permanent deletion.
/// Explains that only unused products (never stocked or billed) can be deleted.
Future<bool?> showPermanentDeleteConfirmDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(ctx.l10n.inventoryDeleteConfirmTitle),
      content: Text(ctx.l10n.inventoryDeleteConfirmBody(productName)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(ctx.l10n.inventoryCancel),
        ),
        FilledButton(
          key: const ValueKey('confirm-permanent-delete-button'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
            foregroundColor: Theme.of(ctx).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(ctx.l10n.inventoryDeletePermanently),
        ),
      ],
    ),
  );
}

/// Dialog shown when a product cannot be permanently deleted because it has history.
/// Leaves the product form visible and offers deactivation as a safe alternative.
Future<bool?> showCannotDeleteProductDialog({
  required BuildContext context,
  required String productName,
  List<String> reasons = const [],
}) {
  final l10n = context.l10n;
  final explanations = reasons
      .map((reason) => _deletionBlockerExplanation(l10n, reason))
      .toList();
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(ctx.l10n.inventoryCannotDeleteTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ctx.l10n.inventoryCannotDeleteBody(productName)),
          const SizedBox(height: 12),
          if (explanations.isEmpty)
            Text(ctx.l10n.inventoryCannotDeleteDefaultReason)
          else
            for (final explanation in explanations) ...[
              Text(explanation),
              const SizedBox(height: 6),
            ],
          const SizedBox(height: 6),
          Text(ctx.l10n.inventoryCannotDeleteAdvice),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(ctx.l10n.inventoryCancel),
        ),
        FilledButton(
          key: const ValueKey('offer-make-inactive-button'),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(ctx.l10n.inventoryMakeInactive),
        ),
      ],
    ),
  );
}

String _deletionBlockerExplanation(AppLocalizations l10n, String reason) =>
    switch (reason) {
      'nonzero_stock' => l10n.inventoryBlockerStock,
      'ledger_history' => l10n.inventoryBlockerLedger,
      'bill_history' => l10n.inventoryBlockerBill,
      _ => l10n.inventoryBlockerOther,
    };
