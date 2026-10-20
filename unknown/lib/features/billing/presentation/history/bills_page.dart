import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:unknown/l10n/app_localizations.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/billing/application/bill_history_controller.dart';
import 'package:unknown/features/billing/application/bill_history_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/history/bill_details_page.dart';
import 'package:unknown/features/billing/presentation/history/bill_history_card.dart';

const billsSearchFieldKey = ValueKey('bills-search-field');
const billsFilterButtonKey = ValueKey('bills-filter-button');
const billsSkeletonKey = ValueKey('bills-skeleton');
const billsErrorKey = ValueKey('bills-error');
const billsRetryKey = ValueKey('bills-retry');
const billsEmptyKey = ValueKey('bills-empty');
const billsActiveFilterClearKey = ValueKey('bills-active-filter-clear');
const billsEmptyClearKey = ValueKey('bills-empty-clear');
const billsLoadMoreKey = ValueKey('bills-load-more');
const billsFilterSheetKey = ValueKey('bills-filter-sheet');
const billsDateRangeKey = ValueKey('bills-date-range');

ValueKey<String> billsStatusChipKey(BillStatus? status) =>
    ValueKey('bills-status-${status?.name ?? 'all'}');

ValueKey<String> billsMethodChipKey(SettlementMethod? method) =>
    ValueKey('bills-method-${method?.name ?? 'all'}');

/// Newest-first reading list of every bill in the active store.
///
/// Content-only: the route chrome and `billing.read` guard come from the Home
/// workspace shell. It reads [billHistoryControllerProvider], pushing Bill
/// Details on tap, and never touches the live product catalog.
class BillsPage extends ConsumerStatefulWidget {
  const BillsPage({super.key});

  @override
  ConsumerState<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends ConsumerState<BillsPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  var _hasLoadedOnce = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadInitial();
    });
  }

  Future<void> _loadInitial() async {
    await ref.read(billHistoryControllerProvider.notifier).loadInitial();
    if (mounted) setState(() => _hasLoadedOnce = true);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      unawaited(ref.read(billHistoryControllerProvider.notifier).loadMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the box in sync when filters are cleared from a chip or the sheet.
    ref.listen(billHistoryControllerProvider.select((state) => state.search), (
      previous,
      next,
    ) {
      if (_searchController.text != next) {
        _searchController.text = next;
      }
    });
    final state = ref.watch(billHistoryControllerProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: billsSearchFieldKey,
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) => ref
                        .read(billHistoryControllerProvider.notifier)
                        .setSearch(value),
                    decoration: InputDecoration(
                      hintText: context.l10n.billingHistorySearchHint,
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.filledTonal(
                  key: billsFilterButtonKey,
                  tooltip: context.l10n.billingHistoryFilters,
                  onPressed: () => _openFilters(context),
                  icon: Badge(
                    isLabelVisible: state.hasActiveFilters,
                    child: const Icon(Icons.tune),
                  ),
                ),
              ],
            ),
            if (state.hasActiveFilters) _ActiveFiltersRow(state: state),
            const SizedBox(height: 12),
            Expanded(child: _buildList(state)),
          ],
        ),
      ),
    );
  }

  Widget _buildList(BillHistoryState state) {
    final controller = ref.read(billHistoryControllerProvider.notifier);

    if (state.items.isEmpty) {
      if (state.isLoadingInitial || !_hasLoadedOnce) {
        return const _SkeletonList();
      }
      if (state.errorMessage != null) {
        return _BillsError(
          message: state.errorMessage!,
          onRetry: () => unawaited(_loadInitial()),
        );
      }
      return _BillsEmpty(
        hasFilters: state.hasActiveFilters,
        onClearFilters: () => unawaited(controller.clearFilters()),
      );
    }

    final showFooter = state.hasMore || state.isLoadingMore;
    return RefreshIndicator(
      onRefresh: _loadInitial,
      child: ListView.separated(
        controller: _scrollController,
        padding: const EdgeInsets.only(bottom: 24),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.items.length + (showFooter ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            return _ListFooter(
              isLoading: state.isLoadingMore,
              errorMessage: state.errorMessage,
              onLoadMore: () => unawaited(controller.loadMore()),
            );
          }
          final bill = state.items[index];
          return BillHistoryCard(bill: bill, onTap: () => _openDetails(bill));
        },
      ),
    );
  }

  Future<void> _openDetails(Bill bill) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BillDetailsPage(billId: bill.id, initialBill: bill),
      ),
    );
  }

  Future<void> _openFilters(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _BillFiltersSheet(),
    );
  }
}

class _ActiveFiltersRow extends ConsumerWidget {
  const _ActiveFiltersRow({required this.state});

  final BillHistoryState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(billHistoryControllerProvider.notifier);
    final range = _rangeLabel(context.l10n, state);
    final search = state.search.trim();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (state.status != null)
                  InputChip(
                    label: Text(
                      context.l10n.billingHistoryStatusChip(
                        billStatusLabel(context.l10n, state.status!),
                      ),
                    ),
                    onDeleted: () => unawaited(controller.setStatus(null)),
                  ),
                if (state.method != null)
                  InputChip(
                    label: Text(
                      context.l10n.billingHistoryMethodChip(
                        settlementMethodLabel(context.l10n, state.method!),
                      ),
                    ),
                    onDeleted: () => unawaited(controller.setMethod(null)),
                  ),
                if (state.dateFrom != null || state.dateTo != null)
                  InputChip(
                    label: Text(context.l10n.billingHistoryDatesChip(range)),
                    onDeleted: () =>
                        unawaited(controller.setDateRange(null, null)),
                  ),
                if (search.isNotEmpty)
                  InputChip(
                    label: Text('“$search”'),
                    onDeleted: () => controller.setSearch(''),
                  ),
              ],
            ),
          ),
          TextButton(
            key: billsActiveFilterClearKey,
            onPressed: () => unawaited(controller.clearFilters()),
            child: Text(context.l10n.billingHistoryClear),
          ),
        ],
      ),
    );
  }
}

class _ListFooter extends StatelessWidget {
  const _ListFooter({
    required this.isLoading,
    required this.errorMessage,
    required this.onLoadMore,
  });

  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    if (errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(
              errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onLoadMore,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.billingTryAgain),
            ),
          ],
        ),
      );
    }
    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: OutlinedButton.icon(
          key: billsLoadMoreKey,
          onPressed: onLoadMore,
          icon: const Icon(Icons.expand_more),
          label: Text(context.l10n.billingLoadOlderBills),
        ),
      ),
    );
  }
}

class _SkeletonList extends StatelessWidget {
  const _SkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: billsSkeletonKey,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: 6,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, _) => Container(
        height: 128,
        decoration: BoxDecoration(
          color: AppColors.raised,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}

class _BillsEmpty extends StatelessWidget {
  const _BillsEmpty({required this.hasFilters, required this.onClearFilters});

  final bool hasFilters;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: billsEmptyKey,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 32),
      children: [
        Column(
          children: [
            const Icon(Icons.receipt_long_outlined, size: 52),
            const SizedBox(height: 14),
            Text(
              hasFilters
                  ? context.l10n.billingHistoryEmptyFilteredTitle
                  : context.l10n.billingHistoryEmptyTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasFilters
                  ? context.l10n.billingHistoryEmptyFilteredBody
                  : context.l10n.billingHistoryEmptyBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (hasFilters) ...[
              const SizedBox(height: 18),
              FilledButton.tonalIcon(
                key: billsEmptyClearKey,
                onPressed: onClearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: Text(context.l10n.billingHistoryClearFilters),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _BillsError extends StatelessWidget {
  const _BillsError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: billsErrorKey,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 32),
      children: [
        Column(
          children: [
            Icon(Icons.cloud_off, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              key: billsRetryKey,
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.billingTryAgain),
            ),
          ],
        ),
      ],
    );
  }
}

class _BillFiltersSheet extends ConsumerWidget {
  const _BillFiltersSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(billHistoryControllerProvider);
    final controller = ref.read(billHistoryControllerProvider.notifier);
    final theme = Theme.of(context);

    return SafeArea(
      key: billsFilterSheetKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.billingHistoryFilters,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 18),
            _SheetLabel(context.l10n.billingHistoryBillStatus),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(
                  key: billsStatusChipKey(null),
                  label: context.l10n.billingHistoryAll,
                  selected: state.status == null,
                  onSelected: () => unawaited(controller.setStatus(null)),
                ),
                for (final status in BillStatus.values)
                  _FilterChip(
                    key: billsStatusChipKey(status),
                    label: billStatusLabel(context.l10n, status),
                    selected: state.status == status,
                    onSelected: () => unawaited(controller.setStatus(status)),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            _SheetLabel(context.l10n.billingHistoryPaymentMethod),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChip(
                  key: billsMethodChipKey(null),
                  label: context.l10n.billingHistoryAll,
                  selected: state.method == null,
                  onSelected: () => unawaited(controller.setMethod(null)),
                ),
                for (final method in SettlementMethod.values)
                  _FilterChip(
                    key: billsMethodChipKey(method),
                    label: settlementMethodLabel(context.l10n, method),
                    selected: state.method == method,
                    onSelected: () => unawaited(controller.setMethod(method)),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            _SheetLabel(context.l10n.billingHistoryDateRange),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: billsDateRangeKey,
              onPressed: () => _pickRange(context, ref),
              icon: const Icon(Icons.date_range_outlined),
              label: Text(_rangeLabel(context.l10n, state)),
            ),
            if (state.dateFrom != null || state.dateTo != null)
              TextButton(
                onPressed: () => unawaited(controller.setDateRange(null, null)),
                child: Text(context.l10n.billingHistoryClearDates),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: Text(context.l10n.billingHistoryDone),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickRange(BuildContext context, WidgetRef ref) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null) return;
    await ref
        .read(billHistoryControllerProvider.notifier)
        .setDateRange(picked.start, picked.end);
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }
}

class _SheetLabel extends StatelessWidget {
  const _SheetLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

String _rangeLabel(AppLocalizations l10n, BillHistoryState state) {
  final from = state.dateFrom;
  final to = state.dateTo;
  if (from == null && to == null) return l10n.billingHistoryAnyDate;
  if (from != null && to != null) {
    return l10n.billingHistoryRange(_formatDate(from), _formatDate(to));
  }
  if (from != null) return l10n.billingHistoryFrom(_formatDate(from));
  return l10n.billingHistoryUntil(_formatDate(to!));
}

String _formatDate(DateTime value) => DateFormat('d MMM yyyy').format(value);
