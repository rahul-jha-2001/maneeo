import 'package:flutter/material.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';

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
      // In expanded review state, the scan guide is hidden under the opaque drawer.
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Place guide in the upper 45% of available space to remain clearly
        // above the collapsed bill drawer and recent-bills rail.
        final guideWidth = (constraints.maxWidth * 0.72).clamp(240.0, 320.0);
        final guideHeight = guideWidth * 0.62;

        return Stack(
          children: [
            // Center-upper reticle frame
            Positioned(
              top: constraints.maxHeight * 0.22,
              left: (constraints.maxWidth - guideWidth) / 2,
              child: IgnorePointer(
                child: SizedBox(
                  width: guideWidth,
                  height: guideHeight,
                  child: Stack(
                    children: [
                      // Reticle frame border with rounded corners
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.6),
                            width: 2,
                          ),
                        ),
                      ),
                      // Corner accents
                      _buildCornerAccents(guideWidth, guideHeight),
                    ],
                  ),
                ),
              ),
            ),

            // Status and confirmation badge positioned beneath reticle
            Positioned(
              top: constraints.maxHeight * 0.22 + guideHeight + 16,
              left: 16,
              right: 16,
              child: IgnorePointer(child: _buildStatusBanner(context)),
            ),

            // Optional suggestion button
            if (showSuggest)
              Positioned(
                top: constraints.maxHeight * 0.22 + guideHeight + 12,
                right: 16,
                child: IconButton.filledTonal(
                  key: suggestBillingItemKey,
                  tooltip: 'Suggest products',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.65),
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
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

  Widget _buildCornerAccents(double width, double height) {
    const accentLength = 20.0;
    const accentWidth = 3.5;
    const color = Colors.white;

    return Stack(
      children: [
        // Top-left
        Positioned(
          top: 0,
          left: 0,
          child: Container(
            width: accentLength,
            height: accentWidth,
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(topLeft: Radius.circular(16)),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          child: Container(
            width: accentWidth,
            height: accentLength,
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(topLeft: Radius.circular(16)),
            ),
          ),
        ),
        // Top-right
        Positioned(
          top: 0,
          right: 0,
          child: Container(
            width: accentLength,
            height: accentWidth,
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(topRight: Radius.circular(16)),
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: Container(
            width: accentWidth,
            height: accentLength,
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(topRight: Radius.circular(16)),
            ),
          ),
        ),
        // Bottom-left
        Positioned(
          bottom: 0,
          left: 0,
          child: Container(
            width: accentLength,
            height: accentWidth,
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(16)),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          child: Container(
            width: accentWidth,
            height: accentLength,
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(16)),
            ),
          ),
        ),
        // Bottom-right
        Positioned(
          bottom: 0,
          right: 0,
          child: Container(
            width: accentLength,
            height: accentWidth,
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(bottomRight: Radius.circular(16)),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          right: 0,
          child: Container(
            width: accentWidth,
            height: accentLength,
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(bottomRight: Radius.circular(16)),
            ),
          ),
        ),
      ],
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
        label = 'Looking up product…';
        break;
      case ScannerStatus.adding:
        bg = Colors.black.withValues(alpha: 0.75);
        icon = const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        );
        label = 'Adding to bill…';
        break;
      case ScannerStatus.added:
        bg = AppColors.success.withValues(alpha: 0.94);
        icon = const Icon(Icons.check_circle, color: Colors.white, size: 16);
        label = 'Item added';
        break;
      case ScannerStatus.rejected:
        bg = AppColors.error.withValues(alpha: 0.94);
        icon = const Icon(Icons.error_outline, color: Colors.white, size: 16);
        label = 'Could not add item';
        break;
      case ScannerStatus.needsQuantity:
        bg = AppColors.warning.withValues(alpha: 0.94);
        icon = const Icon(Icons.scale, color: Colors.white, size: 16);
        label = 'Select quantity';
        break;
      case ScannerStatus.notFound:
        bg = AppColors.copper.withValues(alpha: 0.94);
        icon = const Icon(Icons.help_outline, color: Colors.white, size: 16);
        label = 'Barcode not found';
        break;
      case ScannerStatus.switchingBill:
        bg = Colors.black.withValues(alpha: 0.75);
        icon = const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        );
        label = 'Switching bill…';
        break;
      case ScannerStatus.cameraUnavailable:
        bg = Colors.black.withValues(alpha: 0.75);
        icon = const Icon(
          Icons.no_photography_outlined,
          color: Colors.white,
          size: 16,
        );
        label = 'Camera unavailable';
        break;
      case ScannerStatus.paused:
        bg = Colors.black.withValues(alpha: 0.75);
        icon = const Icon(
          Icons.pause_circle_outline,
          color: Colors.white,
          size: 16,
        );
        label = 'Scanner paused';
        break;
      case ScannerStatus.ready:
        bg = Colors.black.withValues(alpha: 0.6);
        icon = const Icon(
          Icons.center_focus_weak,
          color: Colors.white,
          size: 16,
        );
        label = 'Point camera at barcode';
        break;
    }

    return Center(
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
    );
  }
}
