import 'package:unknown/features/billing/domain/bill.dart';

/// State for the newest-first Bills workspace and a customer's bill history.
///
/// Filters live here so the UI can render chips from one source of truth;
/// [BillHistoryQuery] is built only when a load is issued.
final class BillHistoryState {
  const BillHistoryState({
    this.items = const [],
    this.search = '',
    this.status,
    this.method,
    this.dateFrom,
    this.dateTo,
    this.nextCursor,
    this.isLoadingInitial = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.storeId,
  });

  final List<Bill> items;

  /// Raw search box text. Trimmed before it becomes a query parameter.
  final String search;
  final BillStatus? status;
  final SettlementMethod? method;
  final DateTime? dateFrom;
  final DateTime? dateTo;

  final String? nextCursor;
  final bool isLoadingInitial;
  final bool isLoadingMore;
  final String? errorMessage;
  final String? storeId;

  bool get isEmpty => items.isEmpty;
  bool get hasMore => nextCursor != null;

  bool get hasActiveFilters =>
      search.trim().isNotEmpty ||
      status != null ||
      method != null ||
      dateFrom != null ||
      dateTo != null;

  BillHistoryState copyWith({
    List<Bill>? items,
    String? search,
    BillStatus? Function()? status,
    SettlementMethod? Function()? method,
    DateTime? Function()? dateFrom,
    DateTime? Function()? dateTo,
    String? Function()? nextCursor,
    bool? isLoadingInitial,
    bool? isLoadingMore,
    String? Function()? errorMessage,
    String? Function()? storeId,
  }) {
    return BillHistoryState(
      items: items ?? this.items,
      search: search ?? this.search,
      status: status != null ? status() : this.status,
      method: method != null ? method() : this.method,
      dateFrom: dateFrom != null ? dateFrom() : this.dateFrom,
      dateTo: dateTo != null ? dateTo() : this.dateTo,
      nextCursor: nextCursor != null ? nextCursor() : this.nextCursor,
      isLoadingInitial: isLoadingInitial ?? this.isLoadingInitial,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      storeId: storeId != null ? storeId() : this.storeId,
    );
  }
}
