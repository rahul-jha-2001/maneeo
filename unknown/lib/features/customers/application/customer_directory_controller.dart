import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/customers/application/customer_directory_state.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';

/// Owns pagination, search debounce and store reset for the credit-first
/// customer directory.
///
/// Every load captures a sequence token and the store it started on so a late
/// response from a previous store or filter is discarded. This mirrors the
/// Phase B [BillHistoryController] contract.
class CustomerDirectoryController extends Notifier<CustomerDirectoryState> {
  CustomerDirectoryController({
    CustomerRepository? customerRepository,
    Duration searchDebounce = const Duration(milliseconds: 300),
  }) : _injectedCustomerRepository = customerRepository,
       _debounceDuration = searchDebounce;

  final CustomerRepository? _injectedCustomerRepository;
  final Duration _debounceDuration;

  Timer? _debounce;
  int _seq = 0;

  CustomerRepository get _repo =>
      _injectedCustomerRepository ?? ref.read(customerRepositoryProvider);

  @override
  CustomerDirectoryState build() {
    final storeId = ref.watch(selectedStoreIdProvider);
    _debounce?.cancel();
    _debounce = null;
    _seq++;
    ref.onDispose(() {
      _debounce?.cancel();
      _debounce = null;
    });
    return CustomerDirectoryState(storeId: storeId);
  }

  bool _isCurrent(int seq, String? storeId) =>
      seq == _seq && storeId == ref.read(selectedStoreIdProvider);

  CustomerDirectoryQuery _queryFor(String? cursor) {
    return CustomerDirectoryQuery(
      q: state.search.trim(),
      creditState: state.creditState,
      sort: state.sort,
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
      final page = await _repo.listCustomers(_queryFor(null));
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
      final page = await _repo.listCustomers(_queryFor(cursor));
      if (!_isCurrent(seq, storeId)) return;
      final existingIds = state.items.map((customer) => customer.id).toSet();
      final newItems = page.items.where(
        (customer) => !existingIds.contains(customer.id),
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

  Future<void> setCreditState(CustomerCreditState value) async {
    if (state.creditState == value) return;
    state = state.copyWith(creditState: value);
    await loadInitial();
  }

  Future<void> setSort(CustomerSort value) async {
    if (state.sort == value) return;
    state = state.copyWith(sort: value);
    await loadInitial();
  }

  Future<void> clearFilters() async {
    if (!state.hasActiveFilters) return;
    state = state.copyWith(search: '', creditState: CustomerCreditState.all);
    await loadInitial();
  }

  String _messageFor(Object error) =>
      error is AppException ? error.message : error.toString();
}

final customerDirectoryControllerProvider =
    NotifierProvider<CustomerDirectoryController, CustomerDirectoryState>(
      CustomerDirectoryController.new,
    );
