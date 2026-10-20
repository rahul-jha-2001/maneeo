import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_camera_header.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_scan_guide.dart';

export 'package:unknown/features/billing/presentation/workspace/billing_camera_header.dart'
    show billingHeaderBackKey, billingHeaderSurfaceKey, billingHeaderTorchKey;
export 'package:unknown/features/billing/presentation/workspace/billing_scan_guide.dart'
    show scannerStatusBadgeKey;

const cameraFirstWorkspaceKey = ValueKey('camera-first-billing-workspace');
const billingCameraLayerKey = ValueKey('billing-camera-layer');
const billingScannerPaneKey = ValueKey('billing-scanner-pane');
const billingOverlayHeaderKey = ValueKey('billing-overlay-header');
const billingScanGuideKey = ValueKey('billing-scan-guide');
const billingRecentBillsRailKey = ValueKey('billing-recent-bills-rail');
const billingDrawerKey = ValueKey('billing-drawer');

class CameraFirstBillingWorkspace extends StatelessWidget {
  const CameraFirstBillingWorkspace({
    required this.scanner,
    required this.activeBill,
    required this.scannerStatus,
    required this.drawerState,
    required this.drawer,
    required this.recentBills,
    required this.onBack,
    this.onToggleTorch,
    required this.onOpenMenu,
    this.overflowMenu,
    this.confirmation,
    this.isTorchOn = false,
    this.onSuggest,
    this.showSuggest = false,
    this.statusStrip,
    this.scannerPaneFocusNode,
    super.key,
  });

  final Widget scanner;
  final Bill activeBill;
  final ScannerStatus scannerStatus;
  final BillingDrawerState drawerState;
  final Widget drawer;
  final Widget recentBills;

  /// One compact draft-synchronization status shown under the workspace header.
  final Widget? statusStrip;
  final VoidCallback onBack;
  final VoidCallback? onToggleTorch;
  final VoidCallback onOpenMenu;
  final Widget? overflowMenu;
  final ScanConfirmation? confirmation;
  final bool isTorchOn;
  final VoidCallback? onSuggest;
  final bool showSuggest;

  /// Focus target used when a route or sheet closes without a control to
  /// return to. Owned by the page so it can request focus after recovery.
  final FocusNode? scannerPaneFocusNode;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final collapsedExtentFraction = (0.36 * textScale.clamp(1.0, 2.0))
            .clamp(0.34, 0.72);
        final collapsedExtent = constraints.maxHeight * collapsedExtentFraction;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. Edge-to-edge camera background layer
            KeyedSubtree(
              key: billingCameraLayerKey,
              child: Semantics(
                key: billingScannerPaneKey,
                container: true,
                label: context.l10n.billingScannerPaneSemantic,
                child: Focus(
                  focusNode: scannerPaneFocusNode,
                  child: RepaintBoundary(child: scanner),
                ),
              ),
            ),

            // 2. Scan guide reticle & status overlay
            Positioned.fill(
              key: billingScanGuideKey,
              child: BillingScanGuide(
                status: scannerStatus,
                confirmation: confirmation,
                drawerState: drawerState,
                onSuggest: onSuggest,
                showSuggest: showSuggest,
              ),
            ),

            // 3. Safe-area top header
            Positioned(
              key: billingOverlayHeaderKey,
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: BillingCameraHeader(
                  activeBill: activeBill,
                  scannerStatus: scannerStatus,
                  drawerState: drawerState,
                  onBack: onBack,
                  onToggleTorch: onToggleTorch,
                  onOpenMenu: onOpenMenu,
                  overflowMenu: overflowMenu,
                  isTorchOn: isTorchOn,
                  statusStrip: statusStrip,
                ),
              ),
            ),

            // 4. Floating recent bills rail above the collapsed drawer
            Positioned(
              key: billingRecentBillsRailKey,
              left: 0,
              right: 0,
              bottom: collapsedExtent + 8,
              child: IgnorePointer(
                ignoring: drawerState == BillingDrawerState.expanded,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: drawerState == BillingDrawerState.collapsed
                      ? 1.0
                      : 0.0,
                  child: recentBills,
                ),
              ),
            ),

            // 5. Persistent bill drawer
            KeyedSubtree(key: billingDrawerKey, child: drawer),
          ],
        );
      },
    );
  }
}
