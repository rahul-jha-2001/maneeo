import 'package:flutter/material.dart';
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

  @override
  State<BillingBillDrawer> createState() => _BillingBillDrawerState();
}

class _BillingBillDrawerState extends State<BillingBillDrawer> {
  late final DraggableScrollableController _sheetController;
  static const double _collapsedExtent = 0.32;
  static const double _expandedExtent = 0.90;

  bool _isAnimating = false;
  double _lastReportedExtent = _collapsedExtent;

  @override
  void initState() {
    super.initState();
    _sheetController = DraggableScrollableController();
    _lastReportedExtent = widget.state == BillingDrawerState.expanded
        ? _expandedExtent
        : _collapsedExtent;
  }

  @override
  void didUpdateWidget(BillingBillDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != oldWidget.state && _sheetController.isAttached) {
      _animateToTargetState(widget.state);
    }
  }

  Future<void> _animateToTargetState(BillingDrawerState targetState) async {
    _isAnimating = true;
    final targetExtent = targetState == BillingDrawerState.expanded
        ? _expandedExtent
        : _collapsedExtent;

    try {
      await _sheetController.animateTo(
        targetExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
      if (mounted && targetState == BillingDrawerState.collapsed) {
        widget.onCollapseAnimationCompleted();
      }
    } finally {
      if (mounted) {
        _isAnimating = false;
      }
    }
  }

  @override
  void dispose() {
    _sheetController.dispose();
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
    _lastReportedExtent = notification.extent;
    if (_isAnimating) return;

    if (widget.state == BillingDrawerState.collapsed &&
        notification.extent > 0.32) {
      widget.onExpandRequested();
    } else if (widget.state == BillingDrawerState.expanded &&
        notification.extent < 0.80) {
      widget.onCollapseRequested();
    }

    if (notification.extent <= _collapsedExtent + 0.01 &&
        widget.state == BillingDrawerState.collapsed) {
      widget.onCollapseAnimationCompleted();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isExpanded = widget.state == BillingDrawerState.expanded;
    final initialSize = isExpanded ? _expandedExtent : _collapsedExtent;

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
        minChildSize: _collapsedExtent,
        maxChildSize: _expandedExtent,
        snapSizes: const [_collapsedExtent, _expandedExtent],
        builder: (context, scrollController) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;

          return Material(
            elevation: 8,
            color: colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header (single tap target with unified semantics)
                _buildHeader(context, isExpanded),

                // Content area
                if (isExpanded) ...[
                  Expanded(
                    child: PrimaryScrollController(
                      controller: scrollController,
                      child: widget.expandedCart,
                    ),
                  ),
                  SafeArea(top: false, child: widget.actions),
                ] else ...[
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: widget.collapsedConfirmation,
                      ),
                    ),
                  ),
                  SafeArea(top: false, child: widget.actions),
                ],
              ],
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
    final semanticLabel = isExpanded
        ? 'Collapse Bill ${bill.number} and resume scanner'
        : 'Review Bill ${bill.number}, $itemCount ${itemCount == 1 ? 'item' : 'items'}, total $totalFormatted';

    return Semantics(
      key: billingDrawerHeaderKey,
      container: true,
      button: true,
      expanded: isExpanded,
      excludeSemantics: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleHeaderTap,
        onVerticalDragUpdate: (details) {
          final delta = details.primaryDelta ?? 0;
          if (widget.state == BillingDrawerState.collapsed && delta < -5) {
            widget.onExpandRequested();
          } else if (widget.state == BillingDrawerState.expanded && delta > 5) {
            widget.onCollapseRequested();
          }
        },
        onVerticalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (widget.state == BillingDrawerState.collapsed && velocity < -50) {
            widget.onExpandRequested();
          } else if (widget.state == BillingDrawerState.expanded &&
              velocity > 50) {
            widget.onCollapseRequested();
          }
        },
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
                            isExpanded ? 'Back to scanning' : 'Review bill',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$itemCount ${itemCount == 1 ? 'item' : 'items'} · ',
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
                    ExcludeSemantics(
                      child: Icon(
                        isExpanded
                            ? Icons.keyboard_arrow_down
                            : Icons.keyboard_arrow_up,
                        color: colorScheme.onSurfaceVariant,
                        size: 28,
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
