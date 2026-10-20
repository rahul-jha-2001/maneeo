import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/scanner/presentation/barcode_scan_window.dart';

const scannerStatusBadgeKey = ValueKey('scanner-status-badge');
const suggestBillingItemKey = ValueKey('suggest-billing-item');

class BillingScanGuide extends StatelessWidget {
  const BillingScanGuide({
    required this.status,
    this.confirmation,
    this.drawerState = BillingDrawerState.collapsed,
    this.onSuggest,
    this.showSuggest = false,
    super.key,
  });

  final ScannerStatus status;
  final ScanConfirmation? confirmation;
  final BillingDrawerState drawerState;
  final VoidCallback? onSuggest;
  final bool showSuggest;

  @override
  Widget build(BuildContext context) {
    if (drawerState == BillingDrawerState.expanded) {
      // In expanded review state, the scan guide's visual content is hidden
      // under the opaque drawer, but the guide remains the single live region
      // for scanner status. Announce that scanning is paused for review without
      // mounting a second live region (the camera header copy is excluded from
      // semantics).
      return _announced(
        label: context.l10n.billingStatusReviewAnnounce,
        child: const SizedBox.shrink(),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Place guide in the upper 45% of available space to remain clearly
        // above the collapsed bill drawer and recent-bills rail.
        final scanWindow = calculateBarcodeScanWindow(
          constraints.biggest,
          layout: BarcodeScanWindowLayout.cameraFirst,
        );

        return Stack(
          children: [
            // Status and confirmation badge positioned beneath reticle
            Positioned(
              top: scanWindow.bottom + 16,
              left: 16,
              right: 16,
              child: IgnorePointer(child: _buildStatusBanner(context)),
            ),

            // Optional suggestion button
            if (showSuggest)
              Positioned(
                top: scanWindow.top,
                right: 16,
                child: IconButton.filledTonal(
                  key: suggestBillingItemKey,
                  tooltip: context.l10n.billingSuggestProducts,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.65),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: onSuggest,
                  icon: const Icon(Icons.auto_awesome, size: 20),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildStatusBanner(BuildContext context) {
    if (confirmation != null &&
        (status == ScannerStatus.ready || status == ScannerStatus.added)) {
      final subline = confirmation!.subline;
      return Align(
        alignment: Alignment.center,
        child: _announced(
          label:
              '${confirmation!.headline}${subline != null ? '. $subline' : ''}',
          child: Container(
            key: scannerStatusBadgeKey,
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width - 32,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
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
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        confirmation!.headline,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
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
        bg = Colors.black.withValues(alpha: 0.75);
        icon = const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        );
        label = context.l10n.billingStatusLookingUp;
        break;
      case ScannerStatus.adding:
        bg = Colors.black.withValues(alpha: 0.75);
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
      case ScannerStatus.switchingBill:
        bg = Colors.black.withValues(alpha: 0.75);
        icon = const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        );
        label = context.l10n.billingStatusSwitching;
        break;
      case ScannerStatus.cameraUnavailable:
        bg = Colors.black.withValues(alpha: 0.75);
        icon = const Icon(
          Icons.no_photography_outlined,
          color: Colors.white,
          size: 16,
        );
        label = context.l10n.billingStatusCameraUnavailable;
        break;
      case ScannerStatus.paused:
        bg = Colors.black.withValues(alpha: 0.75);
        icon = const Icon(
          Icons.pause_circle_outline,
          color: Colors.white,
          size: 16,
        );
        label = context.l10n.billingStatusPaused;
        break;
      case ScannerStatus.ready:
        bg = Colors.black.withValues(alpha: 0.6);
        icon = const Icon(
          Icons.center_focus_weak,
          color: Colors.white,
          size: 16,
        );
        label = context.l10n.billingStatusPointCamera;
        break;
    }

    return Center(
      child: _announced(
        label: label,
        child: Container(
          key: scannerStatusBadgeKey,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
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
      ),
    );
  }

  /// Wraps a visible scanner status in the single live region that announces
  /// scanner state changes.
  ///
  /// The guide owns the only live region for scanner status, so the visible
  /// copy is announced exactly once: the child's own text semantics are
  /// excluded and only [label] is exposed.
  Widget _announced({required String label, required Widget child}) {
    return Semantics(
      container: true,
      liveRegion: true,
      excludeSemantics: true,
      label: label,
      child: child,
    );
  }
}
