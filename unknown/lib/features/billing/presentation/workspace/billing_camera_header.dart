import 'package:flutter/material.dart';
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

  String _formatStatusText() {
    if (drawerState == BillingDrawerState.expanded) {
      return 'Scanner paused · Review mode';
    }
    switch (scannerStatus) {
      case ScannerStatus.lookingUp:
        return 'Looking up product…';
      case ScannerStatus.adding:
        return 'Adding to bill…';
      case ScannerStatus.added:
        return 'Item added';
      case ScannerStatus.rejected:
        return 'Could not add item';
      case ScannerStatus.needsQuantity:
        return 'Select quantity';
      case ScannerStatus.notFound:
        return 'Barcode not found';
      case ScannerStatus.switchingBill:
        return 'Switching bill…';
      case ScannerStatus.paused:
        return 'Scanner paused';
      case ScannerStatus.cameraUnavailable:
        return 'Camera unavailable';
      case ScannerStatus.ready:
        return 'Scanner ready';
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
    final billTitle =
        activeBill.displayName != null && activeBill.displayName!.isNotEmpty
        ? '${activeBill.displayName} (${activeBill.numberLabel})'
        : activeBill.numberLabel;

    final statusText = _formatStatusText();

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
                    tooltip: 'Back',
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
                    tooltip: isTorchOn ? 'Turn off flash' : 'Turn on flash',
                    style: _targetStyle(),
                    onPressed: onToggleTorch,
                  ),
                  overflowMenu ??
                      IconButton(
                        key: billingOverflowMenuKey,
                        icon: const Icon(Icons.more_vert, color: Colors.white),
                        tooltip: 'More options',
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
