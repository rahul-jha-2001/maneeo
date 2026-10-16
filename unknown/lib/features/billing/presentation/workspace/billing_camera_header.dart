import 'package:flutter/material.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_header.dart'
    show billingOverflowMenuKey;

const billingHeaderBackKey = ValueKey('billing-header-back');
const billingHeaderTorchKey = ValueKey('billing-header-torch');

class BillingCameraHeader extends StatelessWidget {
  const BillingCameraHeader({
    required this.activeBill,
    required this.scannerStatus,
    required this.drawerState,
    required this.onBack,
    required this.onToggleTorch,
    required this.onOpenMenu,
    this.overflowMenu,
    this.isTorchOn = false,
    super.key,
  });

  final Bill activeBill;
  final ScannerStatus scannerStatus;
  final BillingDrawerState drawerState;
  final VoidCallback onBack;
  final VoidCallback onToggleTorch;
  final VoidCallback onOpenMenu;
  final Widget? overflowMenu;
  final bool isTorchOn;

  String _formatStatusText() {
    if (drawerState == BillingDrawerState.expanded) {
      return 'Scanner paused while reviewing';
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
        return 'Ready to scan';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final billTitle =
        activeBill.displayName != null && activeBill.displayName!.isNotEmpty
        ? '${activeBill.displayName} (Bill #${activeBill.number})'
        : 'Bill #${activeBill.number}';

    final statusText = _formatStatusText();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.75),
            Colors.black.withValues(alpha: 0.35),
            Colors.transparent,
          ],
        ),
      ),
      child: Row(
        children: [
          IconButton(
            key: billingHeaderBackKey,
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            tooltip: 'Back',
            onPressed: onBack,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  billTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  statusText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            key: billingHeaderTorchKey,
            icon: Icon(
              isTorchOn ? Icons.flash_on : Icons.flash_off,
              color: isTorchOn ? Colors.amber : Colors.white,
            ),
            tooltip: isTorchOn ? 'Turn off flash' : 'Turn on flash',
            onPressed: onToggleTorch,
          ),
          overflowMenu ??
              IconButton(
                key: billingOverflowMenuKey,
                icon: const Icon(Icons.more_vert, color: Colors.white),
                tooltip: 'More options',
                onPressed: onOpenMenu,
              ),
        ],
      ),
    );
  }
}
