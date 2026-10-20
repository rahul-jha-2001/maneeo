import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form/product_lifecycle_dialogs.dart';
import 'package:uuid/uuid.dart';

/// Idempotency keys for in-flight restores, keyed by product and version, so
/// an uncertain network result is retried with the same key and a changed
/// product (new version) gets a new one.
final restoreKeysProvider = Provider<Map<String, String>>(
  (ref) => <String, String>{},
);

/// Asks, then restores. Returns the restored product, or null when the user
/// cancelled or the restore did not happen (a message is shown for failures).
Future<Product?> confirmAndRestoreProduct({
  required BuildContext context,
  required WidgetRef ref,
  required Product product,
}) async {
  final confirmed = await showRestoreProductDialog(
    context: context,
    productName: product.name,
  );
  if (confirmed != true || !context.mounted) return null;

  final keys = ref.read(restoreKeysProvider);
  final identity = '${product.id}:${product.version}';
  final key = keys.putIfAbsent(identity, () => const Uuid().v4());
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  try {
    final restored = await ref
        .read(inventoryControllerProvider)
        .restoreProduct(product, idempotencyKey: key);
    keys.remove(identity);
    say(l10n.inventoryRestoredActive(restored.name));
    return restored;
  } on NetworkUnavailableException catch (error) {
    // Uncertain: keep the key so a retry cannot restore twice.
    say(userMessageFor(l10n, error));
  } on VersionConflictException {
    keys.remove(identity);
    say(l10n.inventoryRestoreVersionConflict(product.name));
  } on AppException catch (error) {
    keys.remove(identity);
    say(userMessageFor(l10n, error));
  } catch (error) {
    keys.remove(identity);
    say(l10n.inventoryRestoreFailed(error.toString()));
  }
  return null;
}
