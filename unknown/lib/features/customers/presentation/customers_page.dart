import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/l10n/app_localizations.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/customers/application/customer_directory_controller.dart';
import 'package:unknown/features/customers/application/customer_directory_state.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';
import 'package:unknown/features/customers/presentation/customer_credit_card.dart';
import 'package:unknown/features/customers/presentation/customer_details_page.dart';

const customersSearchFieldKey = ValueKey('customers-search-field');
const customersSkeletonKey = ValueKey('customers-skeleton');
const customersErrorKey = ValueKey('customers-error');
const customersRetryKey = ValueKey('customers-retry');
const customersEmptyKey = ValueKey('customers-empty');
const customersEmptyClearKey = ValueKey('customers-empty-clear');
const customersActiveFilterClearKey = ValueKey('customers-active-filter-clear');
const customersLoadMoreKey = ValueKey('customers-load-more');
const customersSortButtonKey = ValueKey('customers-sort-button');

ValueKey<String> customersCreditFilterKey(CustomerCreditState state) =>
    ValueKey('customers-credit-${state.wireValue}');

ValueKey<String> customersSortItemKey(CustomerSort sort) =>
    ValueKey('customers-sort-${sort.wireValue}');

String customerCreditStateLabel(
  AppLocalizations l10n,
  CustomerCreditState state,
) => switch (state) {
  CustomerCreditState.all => l10n.customersCreditAll,
  CustomerCreditState.hasCredit => l10n.customersCreditHasCredit,
  CustomerCreditState.overdue => l10n.customersCreditOverdue,
};

String customerSortLabel(AppLocalizations l10n, CustomerSort sort) =>
    switch (sort) {
      CustomerSort.outstandingDesc => l10n.customersSortHighestCredit,
      CustomerSort.recentPurchaseDesc => l10n.customersSortRecentPurchase,
      CustomerSort.createdAtDesc => l10n.customersSortNewest,
      CustomerSort.nameAsc => l10n.customersSortNameAsc,
    };

/// Credit-first directory of the active store's customers.
///
/// Content-only: the route chrome and `billing.read` guard come from the Home
/// workspace shell. It reads [customerDirectoryControllerProvider], pushing
/// Customer Details on tap, and never edits or repays credit.
class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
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
    await ref.read(customerDirectoryControllerProvider.notifier).loadInitial();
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
      unawaited(
        ref.read(customerDirectoryControllerProvider.notifier).loadMore(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the box in sync when the search is cleared from a chip.
    ref.listen(
      customerDirectoryControllerProvider.select((state) => state.search),
      (previous, next) {
        if (_searchController.text != next) {
          _searchController.text = next;
        }
      },
    );
    final state = ref.watch(customerDirectoryControllerProvider);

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
                    key: customersSearchFieldKey,
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) => ref
                        .read(customerDirectoryControllerProvider.notifier)
                        .setSearch(value),
                    decoration: InputDecoration(
                      hintText: context.l10n.customersSearchHint,
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                PopupMenuButton<CustomerSort>(
                  key: customersSortButtonKey,
                  tooltip: context.l10n.customersSortTooltip,
                  icon: const Icon(Icons.sort),
                  onSelected: (sort) => unawaited(
                    ref
                        .read(customerDirectoryControllerProvider.notifier)
                        .setSort(sort),
                  ),
                  itemBuilder: (context) => [
                    for (final sort in CustomerSort.values)
                      PopupMenuItem<CustomerSort>(
                        key: customersSortItemKey(sort),
                        value: sort,
                        child: _SortRow(
                          label: customerSortLabel(context.l10n, sort),
                          selected: state.sort == sort,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            _CreditStateChips(selected: state.creditState),
            if (state.hasActiveFilters) _ActiveFiltersRow(state: state),
            const SizedBox(height: 12),
            Expanded(child: _buildList(state)),
          ],
        ),
      ),
    );
  }

  Widget _buildList(CustomerDirectoryState state) {
    final controller = ref.read(customerDirectoryControllerProvider.notifier);

    if (state.items.isEmpty) {
      if (state.isLoadingInitial || !_hasLoadedOnce) {
        return const _SkeletonList();
      }
      if (state.errorMessage != null) {
        return _CustomersError(
          message: state.errorMessage!,
          onRetry: () => unawaited(_loadInitial()),
        );
      }
      return _CustomersEmpty(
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
          final customer = state.items[index];
          return CustomerCreditCard(
            key: customerCreditCardKey(customer.id),
            customer: customer,
            onTap: () => _openDetails(customer),
          );
        },
      ),
    );
  }

  Future<void> _openDetails(CustomerSummary customer) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CustomerDetailsPage(
          customerId: customer.id,
          initialSummary: customer,
        ),
      ),
    );
  }
}

class _SortRow extends StatelessWidget {
  const _SortRow({required this.label, required this.selected});

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        if (selected)
          const Icon(Icons.check, size: 18, color: AppColors.action),
      ],
    );
  }
}

class _CreditStateChips extends ConsumerWidget {
  const _CreditStateChips({required this.selected});

  final CustomerCreditState selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (
            var index = 0;
            index < CustomerCreditState.values.length;
            index++
          ) ...[
            if (index > 0) const SizedBox(width: 8),
            ChoiceChip(
              key: customersCreditFilterKey(CustomerCreditState.values[index]),
              label: Text(
                customerCreditStateLabel(
                  context.l10n,
                  CustomerCreditState.values[index],
                ),
              ),
              selected: selected == CustomerCreditState.values[index],
              onSelected: (_) => unawaited(
                ref
                    .read(customerDirectoryControllerProvider.notifier)
                    .setCreditState(CustomerCreditState.values[index]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActiveFiltersRow extends ConsumerWidget {
  const _ActiveFiltersRow({required this.state});

  final CustomerDirectoryState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(customerDirectoryControllerProvider.notifier);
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
                if (state.creditState != CustomerCreditState.all)
                  InputChip(
                    label: Text(
                      customerCreditStateLabel(context.l10n, state.creditState),
                    ),
                    onDeleted: () => unawaited(
                      controller.setCreditState(CustomerCreditState.all),
                    ),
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
            key: customersActiveFilterClearKey,
            onPressed: () => unawaited(controller.clearFilters()),
            child: Text(context.l10n.customersClearFilter),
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
              label: Text(context.l10n.customersTryAgain),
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
          key: customersLoadMoreKey,
          onPressed: onLoadMore,
          icon: const Icon(Icons.expand_more),
          label: Text(context.l10n.customersLoadMore),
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
      key: customersSkeletonKey,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: 6,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, _) => Container(
        height: 148,
        decoration: BoxDecoration(
          color: AppColors.raised,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}

class _CustomersEmpty extends StatelessWidget {
  const _CustomersEmpty({
    required this.hasFilters,
    required this.onClearFilters,
  });

  final bool hasFilters;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: customersEmptyKey,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 32),
      children: [
        Column(
          children: [
            const Icon(Icons.people_outline, size: 52),
            const SizedBox(height: 14),
            Text(
              hasFilters
                  ? context.l10n.customersEmptyFilteredTitle
                  : context.l10n.customersEmptyTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasFilters
                  ? context.l10n.customersEmptyFilteredBody
                  : context.l10n.customersEmptyBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (hasFilters) ...[
              const SizedBox(height: 18),
              FilledButton.tonalIcon(
                key: customersEmptyClearKey,
                onPressed: onClearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: Text(context.l10n.customersClearFilters),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _CustomersError extends StatelessWidget {
  const _CustomersError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: customersErrorKey,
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
              key: customersRetryKey,
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.customersTryAgain),
            ),
          ],
        ),
      ],
    );
  }
}
