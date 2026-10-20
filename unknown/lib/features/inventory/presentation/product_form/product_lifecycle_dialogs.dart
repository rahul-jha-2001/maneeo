import 'package:flutter/material.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/features/inventory/application/inventory_controller.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/l10n/app_localizations.dart';

/// Asks before leaving the product form with edits that were not saved.
Future<bool?> showDiscardProductChangesDialog({required BuildContext context}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(ctx.l10n.inventoryDiscardTitle),
      content: Text(ctx.l10n.inventoryDiscardBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(ctx.l10n.inventoryKeepEditing),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(ctx.l10n.inventoryDiscard),
        ),
      ],
    ),
  );
}

/// Asks before a product is made inactive. Nothing is deleted: stock, history,
/// ways to sell and barcode ownership are kept and the product can be restored.
Future<bool?> showDeactivateProductDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(ctx.l10n.inventoryStopCarryingTitle),
      content: Text(ctx.l10n.inventoryStopCarryingBody(productName)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(ctx.l10n.inventoryCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(ctx.l10n.inventoryMakeInactive),
        ),
      ],
    ),
  );
}

/// Shows the product identity and asks whether to restore it. Cancel performs
/// no mutation.
Future<bool?> showRestoreProductDialog({
  required BuildContext context,
  required String productName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(ctx.l10n.inventoryRestoreTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            productName,
            style: Theme.of(ctx).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(ctx.l10n.inventoryRestoreBody),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(ctx.l10n.inventoryCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(ctx.l10n.inventoryRestoreTitle),
        ),
      ],
    ),
  );
}

/// Runs a deactivation and returns a user-facing error, or null on success.
Future<String?> executeProductDeactivation({
  required InventoryController controller,
  required Product product,
  required String idempotencyKey,
  required AppLocalizations l10n,
}) async {
  try {
    await controller.deactivateProduct(product, idempotencyKey: idempotencyKey);
    return null;
  } on VersionConflictException {
    return l10n.inventoryChangedSinceOpened;
  } on AppException catch (error) {
    return userMessageFor(l10n, error);
  } catch (error) {
    return l10n.inventoryDeactivateFailed(error.toString());
  }
}
