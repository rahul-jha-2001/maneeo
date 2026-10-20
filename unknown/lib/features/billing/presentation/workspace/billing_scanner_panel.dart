import 'package:flutter/material.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';

const reviewBillButtonKey = ValueKey('review-bill-button');
const suggestBillingItemKey = ValueKey('suggest-billing-item');
const resumeScanningButtonKey = ValueKey('resume-scanning-button');
const scannerStatusBadgeKey = ValueKey('scanner-status-badge');
const defaultScannerPanelHeight = 200.0;

class BillingScannerPanel extends StatelessWidget {
  const BillingScannerPanel({
    required this.activeBill,
    required this.status,
    this.isCollapsed,
    this.drawerState,
    required this.isPaused,
    this.confirmation,
    required this.scannerBuilder,
    required this.onScan,
    required this.onToggleCollapse,
    this.onRetryCamera,
    this.onSuggest,
    this.showSuggest = false,
    this.height = defaultScannerPanelHeight,
    super.key,
  });

  final Bill activeBill;
  final ScannerStatus status;
  final bool? isCollapsed;
  final BillingDrawerState? drawerState;
  final bool isPaused;
  final ScanConfirmation? confirmation;
  final Widget Function(ValueChanged<String> onDetected) scannerBuilder;
  final ValueChanged<String> onScan;
  final VoidCallback onToggleCollapse;
  final VoidCallback? onRetryCamera;

  /// Photographs an item without a barcode and suggests products. Drawn only
  /// when [showSuggest] is true; with it false the panel is exactly as before.
  final VoidCallback? onSuggest;
  final bool showSuggest;

  /// Height of the camera area. The page shrinks this on short screens so the
  /// cart and the pay actions keep room.
  final double height;

  bool get _isReviewState =>
      drawerState == BillingDrawerState.expanded || (isCollapsed ?? false);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isReviewState) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: theme.colorScheme.surfaceContainerLow,
        child: Row(
          children: [
            const Icon(Icons.qr_code_scanner, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.l10n.billingScanningPausedFor(
                  activeBill.numberLabelFor(context.l10n),
                ),
                style: theme.textTheme.bodyMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              key: resumeScanningButtonKey,
              onPressed: onToggleCollapse,
              tooltip: context.l10n.billingResumeScanning,
              icon: const Icon(Icons.camera_alt_outlined, size: 20),
            ),
          ],
        ),
      );
    }

    return Container(
      height: height,
      width: double.infinity,
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!isPaused && status != ScannerStatus.cameraUnavailable)
            scannerBuilder(onScan)
          else
            ColoredBox(
              color: theme.colorScheme.surfaceContainerHighest,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      status == ScannerStatus.cameraUnavailable
                          ? Icons.no_photography_outlined
                          : Icons.pause_circle_outline,
                      size: 36,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      status == ScannerStatus.cameraUnavailable
                          ? context.l10n.billingStatusCameraUnavailable
                          : context.l10n.billingStatusPaused,
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (onRetryCamera != null &&
                        status == ScannerStatus.cameraUnavailable) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: onRetryCamera,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: Text(context.l10n.billingRetry),
                      ),
                    ],
                  ],
                ),
              ),
            ),

          // Header Overlay Controls
          Positioned(
            top: 8,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      activeBill.numberLabelFor(context.l10n),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  key: reviewBillButtonKey,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.6),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onToggleCollapse,
                  icon: const Icon(Icons.keyboard_arrow_up, size: 18),
                  label: Text(
                    context.l10n.billingReviewBill,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),

          // Scanner Status Feedback Banner
          Positioned(
            bottom: 8,
            left: 16,
            right: showSuggest ? 56 : 16,
            child: _buildStatusBanner(context),
          ),

          // Suggest products for an item without a barcode (feature switch)
          if (showSuggest)
            Positioned(
              right: 8,
              bottom: 8,
              child: IconButton.filledTonal(
                key: suggestBillingItemKey,
                tooltip: context.l10n.billingSuggestProducts,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.6),
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onSuggest,
                icon: const Icon(Icons.auto_awesome, size: 18),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusBanner(BuildContext context) {
    if (confirmation != null &&
        (status == ScannerStatus.ready || status == ScannerStatus.added)) {
      final subline = confirmation!.subline;
      return Align(
        alignment: Alignment.center,
        child: Semantics(
          liveRegion: true,
          label:
              '${confirmation!.headline}${subline != null ? '. $subline' : ''}',
          child: Container(
            key: scannerStatusBadgeKey,
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width - 32,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: Colors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        confirmation!.headline,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (subline != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subline,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    Color bg;
    Widget icon;
    String label;

    switch (status) {
      case ScannerStatus.lookingUp:
        bg = Colors.black.withValues(alpha: 0.7);
        icon = const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        );
        label = context.l10n.billingStatusLookingUp;
        break;
      case ScannerStatus.adding:
        bg = Colors.black.withValues(alpha: 0.7);
        icon = const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        );
        label = context.l10n.billingStatusAdding;
        break;
      case ScannerStatus.added:
        bg = AppColors.success.withValues(alpha: 0.94);
        icon = const Icon(Icons.check_circle, color: Colors.white, size: 16);
        label = context.l10n.billingStatusAdded;
        break;
      case ScannerStatus.rejected:
        bg = AppColors.error.withValues(alpha: 0.94);
        icon = const Icon(Icons.error_outline, color: Colors.white, size: 16);
        label = context.l10n.billingStatusRejected;
        break;
      case ScannerStatus.needsQuantity:
        bg = AppColors.warning.withValues(alpha: 0.94);
        icon = const Icon(Icons.scale, color: Colors.white, size: 16);
        label = context.l10n.billingStatusNeedsQuantity;
        break;
      case ScannerStatus.notFound:
        bg = AppColors.copper.withValues(alpha: 0.94);
        icon = const Icon(Icons.help_outline, color: Colors.white, size: 16);
        label = context.l10n.billingStatusNotFound;
        break;
      case ScannerStatus.ready:
      default:
        bg = Colors.black.withValues(alpha: 0.55);
        icon = const Icon(
          Icons.center_focus_weak,
          color: Colors.white,
          size: 16,
        );
        label = context.l10n.billingStatusPointCamera;
        break;
    }

    return Center(
      child: Container(
        key: scannerStatusBadgeKey,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
