import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/application/bill_history_state.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';

/// Owns pagination, search debounce and store reset for a newest-first bill
/// list. Every load captures a sequence token and the store it started on so a
/// late response from a previous store or filter is discarded.
class BillHistoryController extends Notifier<BillHistoryState> {
  BillHistoryController({
    BillingRepository? billingRepository,
    Duration searchDebounce = const Duration(milliseconds: 300),
    String? customerId,
  }) : _injectedBillingRepository = billingRepository,
       _debounceDuration = searchDebounce,
       _scopedCustomerId = customerId;

  final BillingRepository? _injectedBillingRepository;
  final Duration _debounceDuration;

  /// When set, every query is scoped to this customer (used by customer bill
  /// history). The Bills workspace leaves it null.
  final String? _scopedCustomerId;

  Timer? _debounce;
  int _seq = 0;

  BillingRepository get _billingRepo =>
      _injectedBillingRepository ?? ref.read(billingRepositoryProvider);

  @override
  BillHistoryState build() {
    final storeId = ref.watch(selectedStoreIdProvider);
    _debounce?.cancel();
    _debounce = null;
    _seq++;
    ref.onDispose(() {
      _debounce?.cancel();
      _debounce = null;
    });
    return BillHistoryState(storeId: storeId);
  }

  bool _isCurrent(int seq, String? storeId) =>
      seq == _seq && storeId == ref.read(selectedStoreIdProvider);

  BillHistoryQuery _queryFor(String? cursor) {
    final trimmedSearch = state.search.trim();
    return BillHistoryQuery(
      status: state.status?.name,
      method: state.method,
      customerId: _scopedCustomerId,
      search: trimmedSearch.isEmpty ? null : trimmedSearch,
      dateFrom: state.dateFrom,
      dateTo: state.dateTo,
      cursor: cursor,
    );
  }

  /// Reloads the first page for the current filters, discarding any in-flight
  /// load. A pending search debounce is dropped so it cannot fire redundantly.
  Future<void> loadInitial() async {
    _debounce?.cancel();
    _debounce = null;
    final seq = ++_seq;
    final storeId = ref.read(selectedStoreIdProvider);
    state = state.copyWith(
      isLoadingInitial: true,
      isLoadingMore: false,
      errorMessage: () => null,
      nextCursor: () => null,
      storeId: () => storeId,
    );
    try {
      final page = await _billingRepo.listBills(query: _queryFor(null));
      if (!_isCurrent(seq, storeId)) return;
      state = state.copyWith(
        items: List.of(page.items),
        nextCursor: () => page.nextCursor,
        isLoadingInitial: false,
        errorMessage: () => null,
      );
    } catch (error) {
      if (!_isCurrent(seq, storeId)) return;
      state = state.copyWith(
        isLoadingInitial: false,
        errorMessage: () => _messageFor(error),
      );
    }
  }

  /// Appends the next page. Suppressed while a page is already loading or when
  /// the cursor is exhausted, so repeated triggers cannot duplicate rows.
  Future<void> loadMore() async {
    if (state.isLoadingInitial || state.isLoadingMore) return;
    final cursor = state.nextCursor;
    if (cursor == null) return;

    final seq = _seq;
    final storeId = ref.read(selectedStoreIdProvider);
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _billingRepo.listBills(query: _queryFor(cursor));
      if (!_isCurrent(seq, storeId)) return;
      final existingIds = state.items.map((bill) => bill.id).toSet();
      final newItems = page.items.where(
        (bill) => !existingIds.contains(bill.id),
      );
      state = state.copyWith(
        items: [...state.items, ...newItems],
        nextCursor: () => page.nextCursor,
        isLoadingMore: false,
      );
    } catch (error) {
      if (!_isCurrent(seq, storeId)) return;
      state = state.copyWith(
        isLoadingMore: false,
        errorMessage: () => _messageFor(error),
      );
    }
  }

  Future<void> retry() => loadInitial();

  /// Debounced so typing does not fire a request per keystroke. The raw text
  /// updates immediately; only the load waits.
  void setSearch(String value) {
    if (state.search == value) return;
    state = state.copyWith(search: value);
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, loadInitial);
  }

  Future<void> setStatus(BillStatus? status) async {
    if (state.status == status) return;
    state = state.copyWith(status: () => status);
    await loadInitial();
  }

  Future<void> setMethod(SettlementMethod? method) async {
    if (state.method == method) return;
    state = state.copyWith(method: () => method);
    await loadInitial();
  }

  Future<void> setDateRange(DateTime? from, DateTime? to) async {
    if (state.dateFrom == from && state.dateTo == to) return;
    state = state.copyWith(dateFrom: () => from, dateTo: () => to);
    await loadInitial();
  }

  Future<void> clearFilters() async {
    if (!state.hasActiveFilters) return;
    state = state.copyWith(
      search: '',
      status: () => null,
      method: () => null,
      dateFrom: () => null,
      dateTo: () => null,
    );
    await loadInitial();
  }

  String _messageFor(Object error) =>
      error is AppException ? error.message : error.toString();
}

final billHistoryControllerProvider =
    NotifierProvider<BillHistoryController, BillHistoryState>(
      BillHistoryController.new,
    );
