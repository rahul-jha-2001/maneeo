import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/l10n/app_localizations_en.dart';
import 'package:maneeo/l10n/app_localizations.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/billing/application/billing_workspace_controller.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';

const draftSyncStatusKey = ValueKey('draft-sync-status');
const draftSyncLabelKey = ValueKey('draft-sync-label');
const draftSyncHintKey = ValueKey('draft-sync-hint');
const draftSyncRetryKey = ValueKey('draft-sync-retry');

/// The exact checkout-blocked copy required by the offline spec (English
/// reference; the UI renders the localized `billingSyncCheckoutHint`).
const draftSyncCheckoutHint = 'Connect to sync this bill before payment';

/// The exact read-only copy required by the offline spec (English reference;
/// the UI renders the localized `billingSyncReconnectHint`).
const draftSyncReconnectHint = 'Reconnect to continue editing';

ValueKey<String> draftSyncMarkerKey(String billId) =>
    ValueKey('draft-sync-marker-$billId');

/// The visual weight of a draft synchronization state.
enum DraftSyncTone { offline, pending, synced, attention }

/// The resolved label and affordances for the workspace status strip.
@immutable
final class DraftSyncStatusDisplay {
  const DraftSyncStatusDisplay({
    required this.label,
    required this.tone,
    this.canRetry = false,
  });

  final String label;
  final DraftSyncTone tone;

  /// Whether a manual `Retry sync` action should be offered.
  final bool canRetry;

  /// Whether the cashier needs to see this state at all.
  ///
  /// Saving, waiting and synced are routine background work and stay hidden;
  /// only offline, an expired session and a refused bill are shown.
  bool get isVisibleToCashier =>
      tone == DraftSyncTone.offline || tone == DraftSyncTone.attention;
}

/// Resolves the one compact status shown for the workspace.
///
/// Precedence follows the spec's severity order: a draft that needs attention
/// wins over everything, an expired read-only session is next, then the
/// transient local save, then the persistent offline state, then outstanding
/// work, and finally the fully synchronized state.
///
/// Labels are English unless [l10n] is given.
DraftSyncStatusDisplay resolveDraftSyncStatus({
  AppLocalizations? l10n,
  required bool isOffline,
  required bool isSavingLocally,
  required bool isSynchronizing,
  required bool hasPendingLocalWork,
  required bool needsAttention,
  required bool authorizationExpired,
}) {
  final strings = l10n ?? AppLocalizationsEn();
  if (needsAttention) {
    return DraftSyncStatusDisplay(
      label: strings.billingSyncNeedsAttention,
      tone: DraftSyncTone.attention,
      canRetry: true,
    );
  }
  if (authorizationExpired) {
    return DraftSyncStatusDisplay(
      label: strings.billingSyncReconnectHint,
      tone: DraftSyncTone.attention,
    );
  }
  if (isSavingLocally) {
    return DraftSyncStatusDisplay(
      label: strings.billingSyncSavingLocally,
      tone: DraftSyncTone.pending,
    );
  }
  // Offline and pending work retry by themselves (reconnect, resume, the next
  // change), so neither offers a manual retry.
  if (isOffline) {
    return DraftSyncStatusDisplay(
      label: strings.billingSyncOffline,
      tone: DraftSyncTone.offline,
    );
  }
  if (hasPendingLocalWork || isSynchronizing) {
    return DraftSyncStatusDisplay(
      label: strings.billingSyncWaiting,
      tone: DraftSyncTone.pending,
    );
  }
  return DraftSyncStatusDisplay(
    label: strings.billingSyncSynced,
    tone: DraftSyncTone.synced,
  );
}

/// Whether [bill] still holds work that must be synchronized before payment.
bool draftCheckoutBlocked(Bill? bill) {
  if (bill == null) return false;
  return bill.number == null || bill.syncState != DraftSyncState.synced;
}

/// The pure, stateless status presentation shared by the strip and its tests.
class DraftSyncStatusView extends StatelessWidget {
  const DraftSyncStatusView({
    required this.display,
    this.hint,
    this.onRetry,
    super.key,
  });

  final DraftSyncStatusDisplay display;
  final String? hint;
  final VoidCallback? onRetry;

  IconData get _icon => switch (display.tone) {
    DraftSyncTone.offline => Icons.cloud_off_outlined,
    DraftSyncTone.pending => Icons.cloud_upload_outlined,
    DraftSyncTone.synced => Icons.cloud_done_outlined,
    DraftSyncTone.attention => Icons.error_outline,
  };

  Color _color(ColorScheme colorScheme) => switch (display.tone) {
    DraftSyncTone.offline => colorScheme.onSurfaceVariant,
    DraftSyncTone.pending => colorScheme.tertiary,
    DraftSyncTone.synced => AppColors.success,
    DraftSyncTone.attention => colorScheme.error,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final color = _color(colorScheme);
    final label = display.label;
    final hintText = hint;

    return Container(
      key: draftSyncStatusKey,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      child: Row(
        children: [
          Icon(_icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  key: draftSyncLabelKey,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (hintText != null)
                  Text(
                    hintText,
                    key: draftSyncHintKey,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (display.canRetry && onRetry != null)
            Flexible(
              child: TextButton(
                key: draftSyncRetryKey,
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  context.l10n.billingSyncRetry,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The workspace status strip: one compact state driven by connectivity, the
/// cached authorization, the local draft stream, and the sync coordinator.
class DraftSyncStatusStrip extends ConsumerWidget {
  const DraftSyncStatusStrip({this.activeBill, super.key});

  final Bill? activeBill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onlineHint = ref.watch(onlineHintProvider);
    final isOffline = onlineHint.maybeWhen(
      data: (online) => !online,
      orElse: () => false,
    );

    final session = ref.watch(sessionControllerProvider);
    final authorizationExpired =
        session is SessionReady &&
        session.offlineAccess == OfflineAccess.readOnlyExpired;

    final workspace = ref.watch(billingWorkspaceControllerProvider);
    final syncState = ref.watch(draftSyncControllerProvider);

    final needsAttention = workspace.drafts.any(
      (bill) => bill.syncState == DraftSyncState.conflicted,
    );
    final hasPendingLocalWork = workspace.drafts.any(
      (bill) =>
          bill.syncState == DraftSyncState.pending ||
          bill.syncState == DraftSyncState.local,
    );

    final l10n = context.l10n;
    final display = resolveDraftSyncStatus(
      l10n: l10n,
      isOffline: isOffline,
      isSavingLocally: workspace.mutationInFlight,
      isSynchronizing: syncState.isSynchronizing,
      hasPendingLocalWork: hasPendingLocalWork,
      needsAttention: needsAttention,
      authorizationExpired: authorizationExpired,
    );

    if (!display.isVisibleToCashier) return const SizedBox.shrink();

    final bill =
        activeBill ?? workspace.activeBill ?? workspace.drafts.firstOrNull;
    final String? hint;
    if (authorizationExpired) {
      hint = l10n.billingSyncReconnectHint;
    } else if (display.tone != DraftSyncTone.synced &&
        bill != null &&
        (isOffline || draftCheckoutBlocked(bill))) {
      hint = l10n.billingSyncCheckoutHint;
    } else {
      hint = null;
    }

    return DraftSyncStatusView(
      display: display,
      hint: hint,
      onRetry: display.canRetry
          ? () => ref
                .read(draftSyncControllerProvider.notifier)
                .synchronize(reason: DraftSyncReason.manualRetry)
          : null,
    );
  }
}

/// A compact per-draft marker for bill chips and draft cards.
///
/// Renders nothing unless the server refused the draft, so ordinary work,
/// synced or still waiting, stays uncluttered.
class DraftSyncStatusMarker extends StatelessWidget {
  const DraftSyncStatusMarker({
    required this.bill,
    this.showLabel = false,
    super.key,
  });

  final Bill bill;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final (label, icon, color) = switch (bill.syncState) {
      DraftSyncState.conflicted => (
        l10n.billingSyncNeedsAttention,
        Icons.error_outline,
        colorScheme.error,
      ),
      // Waiting work syncs in the background; only a refused bill is marked.
      DraftSyncState.pending ||
      DraftSyncState.local ||
      DraftSyncState.synced => (null, null, null),
    };

    if (label == null) return const SizedBox.shrink();
    final markerKey = draftSyncMarkerKey(bill.id);

    if (!showLabel) {
      return Tooltip(
        message: label,
        child: Icon(icon, key: markerKey, size: 14, color: color),
      );
    }
    return Row(
      key: markerKey,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
