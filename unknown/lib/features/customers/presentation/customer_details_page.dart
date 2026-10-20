import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/presentation/workspace_page.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/billing/application/bill_history_controller.dart';
import 'package:unknown/features/billing/application/bill_history_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/history/bill_details_page.dart';
import 'package:unknown/features/billing/presentation/history/bill_history_card.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';

const customerDetailsLoadingKey = ValueKey('customer-details-loading');
const customerDetailsErrorKey = ValueKey('customer-details-error');
const customerDetailsRetryKey = ValueKey('customer-details-retry');
const customerDetailsTotalKey = ValueKey('customer-details-total');
const customerDetailsHistoryKey = ValueKey('customer-details-history');
const customerDetailsHistoryEmptyKey = ValueKey(
  'customer-details-history-empty',
);
const customerDetailsHistoryErrorKey = ValueKey(
  'customer-details-history-error',
);
const customerDetailsHistoryRetryKey = ValueKey(
  'customer-details-history-retry',
);
const customerDetailsLoadMoreKey = ValueKey('customer-details-load-more');

/// Read-only customer credit profile plus that customer's newest-first bill
/// history.
///
/// It reuses the Phase B [BillHistoryController] scoped to this customer
/// (through a nested [ProviderScope]) and the shared [BillHistoryCard] and
/// [BillDetailsPage] so both workspaces surface the same history UI.
class CustomerDetailsPage extends StatefulWidget {
  const CustomerDetailsPage({
    required this.customerId,
    this.initialSummary,
    super.key,
  });

  final String customerId;
  final CustomerSummary? initialSummary;

  @override
  State<CustomerDetailsPage> createState() => _CustomerDetailsPageState();
}

class _CustomerDetailsPageState extends State<CustomerDetailsPage> {
  List<Object?> _overrides = const [];

  @override
  void initState() {
    super.initState();
    _buildOverrides();
  }

  @override
  void didUpdateWidget(covariant CustomerDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customerId != widget.customerId) {
      _buildOverrides();
    }
  }

  void _buildOverrides() {
    _overrides = [
      billHistoryControllerProvider.overrideWith(
        () => BillHistoryController(customerId: widget.customerId),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: _overrides.cast(),
      child: _CustomerDetailsView(
        customerId: widget.customerId,
        initialSummary: widget.initialSummary,
      ),
    );
  }
}

class _CustomerDetailsView extends ConsumerStatefulWidget {
  const _CustomerDetailsView({
    required this.customerId,
    required this.initialSummary,
  });

  final String customerId;
  final CustomerSummary? initialSummary;

  @override
  ConsumerState<_CustomerDetailsView> createState() =>
      _CustomerDetailsViewState();
}

class _CustomerDetailsViewState extends ConsumerState<_CustomerDetailsView> {
  final _scrollController = ScrollController();
  CustomerSummary? _summary;
  var _isLoadingSummary = false;
  String? _summaryError;
  var _hasLoadedHistory = false;

  @override
  void initState() {
    super.initState();
    _summary = widget.initialSummary;
    _isLoadingSummary = _summary == null;
    _scrollController.addListener(_onScroll);
    unawaited(_loadSummary());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadHistory());
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      unawaited(ref.read(billHistoryControllerProvider.notifier).loadMore());
    }
  }

  Future<void> _loadSummary() async {
    if (_summary == null && mounted) {
      setState(() => _isLoadingSummary = true);
    }
    try {
      final summary = await ref
          .read(customerRepositoryProvider)
          .getCustomerSummary(widget.customerId);
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _isLoadingSummary = false;
        _summaryError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingSummary = false;
        if (_summary == null) {
          _summaryError = _messageFor(error);
        }
      });
    }
  }

  Future<void> _loadHistory() async {
    await ref.read(billHistoryControllerProvider.notifier).loadInitial();
    if (mounted) setState(() => _hasLoadedHistory = true);
  }

  Future<void> _refresh() async {
    await Future.wait([_loadSummary(), _loadHistory()]);
  }

  String _messageFor(Object error) =>
      error is AppException ? error.message : error.toString();

  @override
  Widget build(BuildContext context) {
    final historyState = ref.watch(billHistoryControllerProvider);
    return Scaffold(
      backgroundColor: WorkspacePage.backgroundColor,
      appBar: AppBar(
        title: Text(
          _summary?.displayName ?? context.l10n.customersDetailsTitle,
        ),
      ),
      body: SafeArea(top: false, child: _buildBody(historyState)),
    );
  }

  Widget _buildBody(BillHistoryState history) {
    final summary = _summary;
    if (summary == null) {
      if (_isLoadingSummary) {
        return const Center(
          key: customerDetailsLoadingKey,
          child: CircularProgressIndicator(),
        );
      }
      return _DetailsError(
        message: _summaryError ?? context.l10n.customersNotFound,
        onRetry: () => unawaited(_loadSummary()),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _IdentityCard(summary: summary),
          const SizedBox(height: 12),
          _CreditSummaryCard(summary: summary),
          const SizedBox(height: 20),
          Text(
            context.l10n.customersBillHistory,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          ..._historyWidgets(history),
        ],
      ),
    );
  }

  List<Widget> _historyWidgets(BillHistoryState history) {
    if (history.items.isEmpty) {
      if (history.isLoadingInitial || !_hasLoadedHistory) {
        return const [_HistorySkeleton()];
      }
      if (history.errorMessage != null) {
        return [
          _HistoryError(
            message: history.errorMessage!,
            onRetry: () => unawaited(_loadHistory()),
          ),
        ];
      }
      return const [_HistoryEmpty()];
    }

    final widgets = <Widget>[];
    for (final bill in history.items) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: BillHistoryCard(bill: bill, onTap: () => _openBill(bill)),
        ),
      );
    }
    if (history.errorMessage != null) {
      widgets.add(
        _HistoryError(
          message: history.errorMessage!,
          onRetry: () => unawaited(
            ref.read(billHistoryControllerProvider.notifier).loadMore(),
          ),
        ),
      );
    } else if (history.isLoadingMore) {
      widgets.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (history.hasMore) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: OutlinedButton.icon(
              key: customerDetailsLoadMoreKey,
              onPressed: () => unawaited(
                ref.read(billHistoryControllerProvider.notifier).loadMore(),
              ),
              icon: const Icon(Icons.expand_more),
              label: Text(context.l10n.customersLoadOlderBills),
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  Future<void> _openBill(Bill bill) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BillDetailsPage(billId: bill.id, initialBill: bill),
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.summary});

  final CustomerSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmed = summary.displayName.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : trimmed.characters.first.toUpperCase();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.actionContainer,
                shape: BoxShape.circle,
              ),
              child: Text(
                initial,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: AppColors.action,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    summary.displayName,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    summary.phoneNumber,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreditSummaryCard extends StatelessWidget {
  const _CreditSummaryCard({required this.summary});

  final CustomerSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.customersTotalOutstanding,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              Money.fromPaise(summary.outstandingCreditPaise).format(),
              key: customerDetailsTotalKey,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            _CreditLine(
              label: context.l10n.customersCreditOverdue,
              amountPaise: summary.overdueCreditPaise,
              billCount: summary.overdueBillCount,
              overdue: summary.hasOverdue,
              icon: summary.hasOverdue
                  ? Icons.error_outline
                  : Icons.check_circle_outline,
              emptyText: context.l10n.customersNoOverdueBills,
            ),
            const Divider(height: 22),
            _CreditLine(
              label: context.l10n.customersUpcoming,
              amountPaise: summary.upcomingCreditPaise,
              billCount: summary.upcomingBillCount,
              overdue: false,
              icon: summary.upcomingCreditPaise > 0
                  ? Icons.schedule
                  : Icons.check_circle_outline,
              emptyText: context.l10n.customersNoUpcomingBills,
            ),
          ],
        ),
      ),
    );
  }
}

class _CreditLine extends StatelessWidget {
  const _CreditLine({
    required this.label,
    required this.amountPaise,
    required this.billCount,
    required this.overdue,
    required this.icon,
    required this.emptyText,
  });

  final String label;
  final int amountPaise;
  final int billCount;
  final bool overdue;
  final IconData icon;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = overdue
        ? AppColors.warning
        : theme.colorScheme.onSurfaceVariant;
    final count = billCount;
    final detail = count > 0
        ? (overdue
              ? context.l10n.customersOverdueBillCount(count)
              : context.l10n.customersUpcomingBillCount(count))
        : emptyText;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: foreground),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              Money.fromPaise(amountPaise).format(),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: overdue ? AppColors.warning : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      key: customerDetailsHistoryKey,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Container(
            height: 128,
            decoration: BoxDecoration(
              color: AppColors.raised,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ],
      ],
    );
  }
}

class _HistoryEmpty extends StatelessWidget {
  const _HistoryEmpty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: customerDetailsHistoryEmptyKey,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
      child: Column(
        children: [
          const Icon(Icons.receipt_long_outlined, size: 44),
          const SizedBox(height: 12),
          Text(
            context.l10n.customersNoBillsTitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.customersNoBillsBody,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: customerDetailsHistoryErrorKey,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
      child: Column(
        children: [
          Icon(Icons.cloud_off, size: 40, color: theme.colorScheme.error),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: customerDetailsHistoryRetryKey,
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(context.l10n.customersTryAgain),
          ),
        ],
      ),
    );
  }
}

class _DetailsError extends StatelessWidget {
  const _DetailsError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: customerDetailsErrorKey,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: customerDetailsRetryKey,
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.customersTryAgain),
            ),
          ],
        ),
      ),
    );
  }
}
