import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/offline/application/offline_providers.dart';
import 'package:unknown/features/offline/domain/offline_models.dart';
import 'package:unknown/l10n/app_localizations.dart';

/// The exact read-only copy required by the offline spec for blocked writes.
const inventoryOfflineMutationMessage =
    'Internet is required to change inventory';

/// The keyed banner shown on inventory surfaces while writes are blocked.
const inventoryOfflineNoticeKey = ValueKey('inventory-offline-notice');

/// The prefix used to label stock figures cached by the last sync.
const cachedStockLabelPrefix = 'Last checked';

/// Whether an availability hint that has not settled yet should read as offline.
///
/// A missing or errored hint is not evidence of a lost connection, so the guard
/// fails open and lets backend errors stay authoritative.
bool isOfflineHint(AsyncValue<bool> hint) =>
    hint.maybeWhen(data: (online) => !online, orElse: () => false);

/// Whether inventory writes must be blocked for the given offline signals.
///
/// Cached authorization that has expired leaves the catalogue readable but
/// read-only, exactly like a confirmed loss of connectivity.
bool inventoryWritesBlocked({
  required bool offline,
  required OfflineAccess? offlineAccess,
}) {
  return offline || offlineAccess == OfflineAccess.readOnlyExpired;
}

/// Watches the shared offline signals for one inventory surface.
bool watchInventoryWritesBlocked(WidgetRef ref) {
  final session = ref.watch(sessionControllerProvider);
  final access = session is SessionReady ? session.offlineAccess : null;
  return inventoryWritesBlocked(
    offline: isOfflineHint(ref.watch(onlineHintProvider)),
    offlineAccess: access,
  );
}

/// Whether a cached stock figure should carry its `Last checked` label.
bool shouldShowCachedStockLabel({
  required bool writesBlocked,
  required DateTime? syncedAt,
}) => writesBlocked && syncedAt != null;

/// Formats the cached stock caption, e.g. `Last checked 14:05`.
String formatCachedStockLabel(DateTime syncedAt, {AppLocalizations? l10n}) {
  final local = syncedAt.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  if (l10n != null) return l10n.inventoryLastChecked('$hh:$mm');
  return '$cachedStockLabelPrefix $hh:$mm';
}

/// A compact banner explaining why inventory controls are read-only.
class InventoryOfflineNotice extends StatelessWidget {
  const InventoryOfflineNotice({this.message, super.key});

  /// Overrides the default copy; the guard always passes no override.
  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: inventoryOfflineNoticeKey,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message ?? context.l10n.inventoryOfflineMutation,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
