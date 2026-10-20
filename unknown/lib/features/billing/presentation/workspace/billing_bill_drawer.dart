import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';

const billingDrawerHeaderKey = ValueKey('billing-drawer-header');

class BillingBillDrawer extends StatefulWidget {
  const BillingBillDrawer({
    required this.state,
    required this.bill,
    required this.collapsedConfirmation,
    required this.expandedCart,
    required this.actions,
    required this.onExpandRequested,
    required this.onCollapseRequested,
    required this.onCollapseAnimationCompleted,
    this.sheetController,
    super.key,
  });

  final BillingDrawerState state;
  final Bill bill;
  final Widget collapsedConfirmation;
  final Widget expandedCart;
  final Widget actions;
  final VoidCallback onExpandRequested;
  final VoidCallback onCollapseRequested;
  final VoidCallback onCollapseAnimationCompleted;
  final DraggableScrollableController? sheetController;

  @override
  State<BillingBillDrawer> createState() => _BillingBillDrawerState();
}

class _BillingBillDrawerState extends State<BillingBillDrawer> {
  DraggableScrollableController? _internalSheetController;
  DraggableScrollableController get _sheetController =>
      widget.sheetController ?? _internalSheetController!;
  static const double _expandedExtent = 0.90;

  bool _isAnimating = false;

  @override
  void initState() {
    super.initState();
    if (widget.sheetController == null) {
      _internalSheetController = DraggableScrollableController();
    }
  }

  @override
  void didUpdateWidget(BillingBillDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sheetController != oldWidget.sheetController) {
      if (oldWidget.sheetController == null) {
        _internalSheetController?.dispose();
        _internalSheetController = null;
      }
      if (widget.sheetController == null) {
        _internalSheetController = DraggableScrollableController();
      }
    }
    if (widget.state != oldWidget.state) {
      final targetState = widget.state;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            widget.state != targetState ||
            !_sheetController.isAttached) {
          return;
        }
        _animateToTargetState(targetState);
      });
    }
  }

  double _getCollapsedExtent(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    return (0.36 * textScale.clamp(1.0, 2.0)).clamp(0.34, 0.72);
  }

  Future<void> _animateToExtent(double targetExtent) async {
    _isAnimating = true;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      _sheetController.jumpTo(targetExtent);
      _isAnimating = false;
      return;
    }

    try {
      await _sheetController.animateTo(
        targetExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    } finally {
      if (mounted) {
        _isAnimating = false;
      }
    }
  }

  Future<void> _animateToTargetState(BillingDrawerState targetState) async {
    final targetExtent = targetState == BillingDrawerState.expanded
        ? _expandedExtent
        : _getCollapsedExtent(context);
    await _animateToExtent(targetExtent);
    if (mounted && targetState == BillingDrawerState.collapsed) {
      widget.onCollapseAnimationCompleted();
    }
  }

  @override
  void dispose() {
    _internalSheetController?.dispose();
    super.dispose();
  }

  void _handleHeaderTap() {
    if (widget.state == BillingDrawerState.collapsed) {
      widget.onExpandRequested();
    } else {
      widget.onCollapseRequested();
    }
  }

  void _onNotification(DraggableScrollableNotification notification) {
    if (_isAnimating) return;

    final collapsedExtent = _getCollapsedExtent(context);

    // Only decide collapsed versus expanded after settling at the snap boundaries.
    if (widget.state == BillingDrawerState.collapsed &&
        notification.extent >= _expandedExtent - 0.01) {
      widget.onExpandRequested();
    } else if (widget.state == BillingDrawerState.expanded &&
        notification.extent <= collapsedExtent + 0.01) {
      widget.onCollapseRequested();
      widget.onCollapseAnimationCompleted();
    }

    if (notification.extent <= collapsedExtent + 0.01 &&
        widget.state == BillingDrawerState.collapsed) {
      widget.onCollapseAnimationCompleted();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isExpanded = widget.state == BillingDrawerState.expanded;
    final collapsedExtent = _getCollapsedExtent(context);
    final initialSize = isExpanded ? _expandedExtent : collapsedExtent;

    return NotificationListener<DraggableScrollableNotification>(
      onNotification: (notification) {
        _onNotification(notification);
        return false;
      },
      child: DraggableScrollableSheet(
        controller: _sheetController,
        snap: true,
        shouldCloseOnMinExtent: false,
        initialChildSize: initialSize,
        minChildSize: collapsedExtent,
        maxChildSize: _expandedExtent,
        snapSizes: [collapsedExtent, _expandedExtent],
        builder: (context, scrollController) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;

          return Material(
            elevation: 8,
            color: colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: isExpanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header (single tap target with unified semantics)
                      _buildHeader(context, isExpanded),

                      // Content area
                      Expanded(
                        child: PrimaryScrollController(
                          controller: scrollController,
                          child: widget.expandedCart,
                        ),
                      ),
                      SafeArea(top: false, child: widget.actions),
                    ],
                  )
                : SingleChildScrollView(
                    controller: scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header (single tap target with unified semantics)
                        _buildHeader(context, isExpanded),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: widget.collapsedConfirmation,
                        ),
                        SafeArea(top: false, child: widget.actions),
                      ],
                    ),
                  ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isExpanded) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bill = widget.bill;
    final itemCount = bill.lines.length;
    final totalFormatted = Money.fromPaise(bill.totalPaise).format();
    final l10n = context.l10n;
    final serverNumber = bill.number;
    final ordinal = bill.localOrdinal;
    final billNumber = serverNumber != null
        ? '$serverNumber'
        : (ordinal != null
              ? l10n.billingBillNewOrdinal(ordinal)
              : l10n.billingBillDraft);
    final semanticLabel = isExpanded
        ? l10n.billingDrawerCollapseSemantic(billNumber)
        : l10n.billingDrawerReviewSemantic(
            billNumber,
            itemCount,
            totalFormatted,
          );

    return Semantics(
      key: billingDrawerHeaderKey,
      container: true,
      button: true,
      expanded: isExpanded,
      excludeSemantics: true,
      label: semanticLabel,
      onTap: _handleHeaderTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: isExpanded
            ? (details) {
                if (!_sheetController.isAttached) return;
                final height = MediaQuery.sizeOf(context).height;
                if (height <= 0) return;
                final delta = details.primaryDelta ?? 0;
                final collapsedExtent = _getCollapsedExtent(context);
                final newExtent = (_sheetController.size - (delta / height))
                    .clamp(collapsedExtent, _expandedExtent);
                _sheetController.jumpTo(newExtent);
              }
            : null,
        onVerticalDragEnd: isExpanded
            ? (details) async {
                if (!_sheetController.isAttached) return;
                final collapsedExtent = _getCollapsedExtent(context);
                final midpoint = (collapsedExtent + _expandedExtent) / 2;
                final velocity = details.primaryVelocity ?? 0;
                final target = velocity > 300
                    ? collapsedExtent
                    : velocity < -300
                    ? _expandedExtent
                    : (_sheetController.size < midpoint
                          ? collapsedExtent
                          : _expandedExtent);
                await _animateToExtent(target);
                if (target <= collapsedExtent + 0.01) {
                  widget.onCollapseRequested();
                  widget.onCollapseAnimationCompleted();
                } else {
                  widget.onExpandRequested();
                }
              }
            : null,
        child: InkWell(
          onTap: _handleHeaderTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Decorative drag handle
                ExcludeSemantics(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.4,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isExpanded
                                ? l10n.billingDrawerBackToScanning
                                : l10n.billingReviewBill,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${l10n.billingItemCount(itemCount)} · ',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                totalFormatted,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
