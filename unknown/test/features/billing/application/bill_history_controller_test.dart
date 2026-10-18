import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/application/bill_history_controller.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';

void main() {
  late _FakeBillingRepository repo;

  ProviderContainer newContainer({
    Duration debounce = Duration.zero,
    String? customerId,
  }) {
    repo = _FakeBillingRepository();
    final container = ProviderContainer(
      overrides: [
        billHistoryControllerProvider.overrideWith(
          () => BillHistoryController(
            billingRepository: repo,
            searchDebounce: debounce,
            customerId: customerId,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  BillHistoryController controllerOf(ProviderContainer container) =>
      container.read(billHistoryControllerProvider.notifier);

  test('loadInitial exposes items and stores the next cursor', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    repo.listResult = (_) async =>
        BillPage(items: [_bill(5), _bill(4)], nextCursor: '4');

    await controller.loadInitial();

    final state = container.read(billHistoryControllerProvider);
    expect(state.items.map((bill) => bill.number), [5, 4]);
    expect(state.nextCursor, '4');
    expect(state.isLoadingInitial, isFalse);
    expect(state.errorMessage, isNull);
    expect(repo.queries.single.cursor, isNull);
  });

  test('loadMore appends the next page and drops duplicate ids', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    repo.listResult = (query) async => query.cursor == null
        ? BillPage(items: [_bill(3), _bill(2)], nextCursor: '2')
        : BillPage(items: [_bill(2), _bill(1)]);

    await controller.loadInitial();
    await controller.loadMore();

    final state = container.read(billHistoryControllerProvider);
    expect(state.items.map((bill) => bill.number), [3, 2, 1]);
    expect(state.hasMore, isFalse);
    expect(repo.queries.map((query) => query.cursor), [null, '2']);
  });

  test('repeated loadMore is suppressed while a page is in flight', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    final pending = Completer<BillPage>();
    repo.listResult = (query) {
      if (query.cursor == null) {
        return Future.value(BillPage(items: [_bill(3)], nextCursor: '3'));
      }
      return pending.future;
    };

    await controller.loadInitial();
    final first = controller.loadMore();
    final second = controller.loadMore();
    pending.complete(const BillPage(items: []));
    await Future.wait([first, second]);

    expect(repo.queries, hasLength(2));
    expect(
      container.read(billHistoryControllerProvider).isLoadingMore,
      isFalse,
    );
  });

  test(
    'changing a filter resets pagination and rejects a stale response',
    () async {
      final container = newContainer();
      final controller = controllerOf(container);
      final stale = Completer<BillPage>();
      repo.listResult = (query) {
        if (query.status == null) return stale.future;
        return Future.value(BillPage(items: [_bill(9)]));
      };

      final pending = controller.loadInitial();
      await Future<void>.delayed(Duration.zero);
      await controller.setStatus(BillStatus.completed);
      stale.complete(BillPage(items: [_bill(1, status: 'draft')]));
      await pending;

      final state = container.read(billHistoryControllerProvider);
      expect(state.status, BillStatus.completed);
      expect(state.items.map((bill) => bill.number), [9]);
    },
  );

  test('store change resets state and discards the old store load', () async {
    final container = newContainer();
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-a');
    final controller = controllerOf(container);
    final delayed = Completer<BillPage>();
    repo.listResult = (_) => delayed.future;

    final pending = controller.loadInitial();
    await Future<void>.delayed(Duration.zero);

    container.read(selectedStoreIdProvider.notifier).setStoreId('store-b');
    final resetState = container.read(billHistoryControllerProvider);
    expect(resetState.storeId, 'store-b');
    expect(resetState.items, isEmpty);

    delayed.complete(BillPage(items: [_bill(1)]));
    await pending;

    final state = container.read(billHistoryControllerProvider);
    expect(state.storeId, 'store-b');
    expect(state.items, isEmpty);
  });

  test('errors surface inline and retry recovers', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    repo.listResult = (_) =>
        Future.error(const NetworkUnavailableException('offline'));

    await controller.loadInitial();

    var state = container.read(billHistoryControllerProvider);
    expect(state.isLoadingInitial, isFalse);
    expect(state.errorMessage, 'offline');
    expect(state.items, isEmpty);

    repo.listResult = (_) async => BillPage(items: [_bill(1)]);
    await controller.retry();

    state = container.read(billHistoryControllerProvider);
    expect(state.errorMessage, isNull);
    expect(state.items.map((bill) => bill.number), [1]);
  });

  test('an empty page is an empty state, not an error', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    repo.listResult = (_) async => const BillPage(items: []);

    await controller.loadInitial();

    final state = container.read(billHistoryControllerProvider);
    expect(state.isEmpty, isTrue);
    expect(state.isLoadingInitial, isFalse);
    expect(state.errorMessage, isNull);
    expect(state.hasMore, isFalse);
  });

  test(
    'method and date filters produce a typed query with no cursor',
    () async {
      final container = newContainer();
      final controller = controllerOf(container);

      await controller.setMethod(SettlementMethod.credit);
      await controller.setDateRange(
        DateTime(2026, 10, 1),
        DateTime(2026, 10, 5),
      );

      final query = repo.queries.last;
      expect(query.method, SettlementMethod.credit);
      expect(query.dateFrom, DateTime(2026, 10, 1));
      expect(query.dateTo, DateTime(2026, 10, 5));
      expect(query.cursor, isNull);
    },
  );

  test('clearFilters drops every filter and reloads once', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    await controller.setStatus(BillStatus.completed);
    await controller.setMethod(SettlementMethod.cash);
    final countBefore = repo.queries.length;

    await controller.clearFilters();

    final state = container.read(billHistoryControllerProvider);
    expect(state.hasActiveFilters, isFalse);
    expect(state.status, isNull);
    expect(state.method, isNull);
    expect(repo.queries, hasLength(countBefore + 1));
    expect(repo.queries.last.status, isNull);
    expect(repo.queries.last.method, isNull);
  });

  test('a scoped customer id is applied to every query', () async {
    final container = newContainer(customerId: 'c-42');
    final controller = controllerOf(container);

    await controller.loadInitial();

    expect(repo.queries.single.customerId, 'c-42');
  });

  testWidgets('search waits for the debounce window before loading', (
    tester,
  ) async {
    final container = newContainer(debounce: const Duration(milliseconds: 300));
    final controller = controllerOf(container);

    controller.setSearch('a');
    controller.setSearch(' an ');
    expect(controller.state.search, ' an ');
    expect(repo.queries, isEmpty);

    await tester.pump(const Duration(milliseconds: 299));
    expect(repo.queries, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(repo.queries, hasLength(1));
    expect(repo.queries.single.search, 'an');
  });
}

Bill _bill(int number, {String status = 'completed'}) => Bill(
  id: 'bill-$number',
  number: number,
  status: BillStatus.values.byName(status),
  lines: const [],
  createdAt: DateTime.utc(2026, 10, 1),
  updatedAt: DateTime.utc(2026, 10, 1),
);

class _FakeBillingRepository
    with BillingRepositoryDraftWatch
    implements BillingRepository {
  final List<BillHistoryQuery> queries = [];
  Future<BillPage> Function(BillHistoryQuery query)? listResult;

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) {
    queries.add(query);
    return listResult?.call(query) ?? Future.value(const BillPage(items: []));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
