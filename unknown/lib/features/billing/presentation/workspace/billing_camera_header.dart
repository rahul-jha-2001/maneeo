import 'package:flutter/material.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_header.dart'
    show billingOverflowMenuKey;

const billingHeaderBackKey = ValueKey('billing-header-back');
const billingHeaderTorchKey = ValueKey('billing-header-torch');
const billingHeaderSurfaceKey = ValueKey('billing-header-surface');

class BillingCameraHeader extends StatelessWidget {
  const BillingCameraHeader({
    required this.activeBill,
    required this.scannerStatus,
    required this.drawerState,
    required this.onBack,
    this.onToggleTorch,
    required this.onOpenMenu,
    this.overflowMenu,
    this.isTorchOn = false,
    this.statusStrip,
    super.key,
  });

  final Bill activeBill;
  final ScannerStatus scannerStatus;
  final BillingDrawerState drawerState;
  final VoidCallback onBack;
  final VoidCallback? onToggleTorch;
  final VoidCallback onOpenMenu;
  final Widget? overflowMenu;
  final bool isTorchOn;

  /// Optional compact status shown directly below the header surface.
  final Widget? statusStrip;

  String _formatStatusText(BuildContext context) {
    final l10n = context.l10n;
    if (drawerState == BillingDrawerState.expanded) {
      return l10n.billingStatusReviewMode;
    }
    switch (scannerStatus) {
      case ScannerStatus.lookingUp:
        return l10n.billingStatusLookingUp;
      case ScannerStatus.adding:
        return l10n.billingStatusAdding;
      case ScannerStatus.added:
        return l10n.billingStatusAdded;
      case ScannerStatus.rejected:
        return l10n.billingStatusRejected;
      case ScannerStatus.needsQuantity:
        return l10n.billingStatusNeedsQuantity;
      case ScannerStatus.notFound:
        return l10n.billingStatusNotFound;
      case ScannerStatus.switchingBill:
        return l10n.billingStatusSwitching;
      case ScannerStatus.paused:
        return l10n.billingStatusPaused;
      case ScannerStatus.cameraUnavailable:
        return l10n.billingStatusCameraUnavailable;
      case ScannerStatus.ready:
        return l10n.billingStatusReady;
    }
  }

  Color _statusColor() {
    if (drawerState == BillingDrawerState.expanded) return Colors.white70;
    switch (scannerStatus) {
      case ScannerStatus.ready:
      case ScannerStatus.added:
        return const Color(0xFF62E58C);
      case ScannerStatus.lookingUp:
      case ScannerStatus.adding:
      case ScannerStatus.needsQuantity:
      case ScannerStatus.switchingBill:
        return const Color(0xFFFFCC66);
      case ScannerStatus.notFound:
      case ScannerStatus.rejected:
      case ScannerStatus.cameraUnavailable:
        return const Color(0xFFFF8A80);
      case ScannerStatus.paused:
        return Colors.white70;
    }
  }

  /// Every camera/header control keeps a 48 by 48 logical-pixel target.
  ButtonStyle _targetStyle() =>
      IconButton.styleFrom(minimumSize: const Size(48, 48));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final numberLabel = activeBill.numberLabelFor(context.l10n);
    final billTitle =
        activeBill.displayName != null && activeBill.displayName!.isNotEmpty
        ? context.l10n.billingBillTitleNamed(
            activeBill.displayName!,
            numberLabel,
          )
        : numberLabel;

    final statusText = _formatStatusText(context);

    final statusColor = _statusColor();

    final strip = statusStrip;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            key: billingHeaderSurfaceKey,
            color: Colors.black.withValues(alpha: 0.88),
            elevation: 3,
            shadowColor: Colors.black54,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: 72,
              child: Row(
                children: [
                  IconButton(
                    key: billingHeaderBackKey,
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    tooltip: context.l10n.billingBack,
                    style: _targetStyle(),
                    onPressed: onBack,
                  ),
                  Flexible(
                    flex: 3,
                    child: Text(
                      billTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: ExcludeSemantics(
                      // The scan guide is the single live-region source for
                      // scanner status; this duplicate copy stays visible but
                      // is not announced twice.
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              statusText,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    key: billingHeaderTorchKey,
                    icon: Icon(
                      isTorchOn ? Icons.flash_on : Icons.flash_off,
                      color: isTorchOn ? const Color(0xFFFFCC66) : Colors.white,
                    ),
                    tooltip: isTorchOn
                        ? context.l10n.billingFlashOff
                        : context.l10n.billingFlashOn,
                    style: _targetStyle(),
                    onPressed: onToggleTorch,
                  ),
                  overflowMenu ??
                      IconButton(
                        key: billingOverflowMenuKey,
                        icon: const Icon(Icons.more_vert, color: Colors.white),
                        tooltip: context.l10n.billingMenuMoreOptions,
                        style: _targetStyle(),
                        onPressed: onOpenMenu,
                      ),
                ],
              ),
            ),
          ),
          if (strip != null) ...[
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(16), child: strip),
          ],
        ],
      ),
    );
  }
}
