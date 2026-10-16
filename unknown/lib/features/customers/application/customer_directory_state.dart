import 'package:unknown/features/customers/domain/customer_summary.dart';

/// State for the credit-first Customers directory.
///
/// Filters live here so the UI renders chips from one source of truth;
/// [CustomerDirectoryQuery] is built only when a load is issued.
final class CustomerDirectoryState {
  const CustomerDirectoryState({
    this.items = const [],
    this.search = '',
    this.creditState = CustomerCreditState.all,
    this.sort = CustomerSort.outstandingDesc,
    this.nextCursor,
    this.isLoadingInitial = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.storeId,
  });

  final List<CustomerSummary> items;

  /// Raw search box text. Trimmed before it becomes a query parameter.
  final String search;
  final CustomerCreditState creditState;
  final CustomerSort sort;

  final String? nextCursor;
  final bool isLoadingInitial;
  final bool isLoadingMore;
  final String? errorMessage;
  final String? storeId;

  bool get isEmpty => items.isEmpty;
  bool get hasMore => nextCursor != null;

  bool get hasActiveFilters =>
      search.trim().isNotEmpty || creditState != CustomerCreditState.all;

  CustomerDirectoryState copyWith({
    List<CustomerSummary>? items,
    String? search,
    CustomerCreditState? creditState,
    CustomerSort? sort,
    String? Function()? nextCursor,
    bool? isLoadingInitial,
    bool? isLoadingMore,
    String? Function()? errorMessage,
    String? Function()? storeId,
  }) {
    return CustomerDirectoryState(
      items: items ?? this.items,
      search: search ?? this.search,
      creditState: creditState ?? this.creditState,
      sort: sort ?? this.sort,
      nextCursor: nextCursor != null ? nextCursor() : this.nextCursor,
      isLoadingInitial: isLoadingInitial ?? this.isLoadingInitial,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      storeId: storeId != null ? storeId() : this.storeId,
    );
  }
}
