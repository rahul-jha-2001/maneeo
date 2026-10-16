import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/customers/application/customer_directory_controller.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';

void main() {
  late _FakeCustomerRepository repo;

  ProviderContainer newContainer({Duration debounce = Duration.zero}) {
    repo = _FakeCustomerRepository();
    final container = ProviderContainer(
      overrides: [
        customerDirectoryControllerProvider.overrideWith(
          () => CustomerDirectoryController(
            customerRepository: repo,
            searchDebounce: debounce,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  CustomerDirectoryController controllerOf(ProviderContainer container) =>
      container.read(customerDirectoryControllerProvider.notifier);

  test('loadInitial exposes items and stores the next cursor', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    repo.listResult = (_) async => CustomerPage(
      items: [_customer('c-2'), _customer('c-1')],
      nextCursor: 'next',
    );

    await controller.loadInitial();

    final state = container.read(customerDirectoryControllerProvider);
    expect(state.items.map((customer) => customer.id), ['c-2', 'c-1']);
    expect(state.nextCursor, 'next');
    expect(state.isLoadingInitial, isFalse);
    expect(state.errorMessage, isNull);
    expect(repo.queries.single.cursor, isNull);
  });

  test('loadMore appends the next page and drops duplicate ids', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    repo.listResult = (query) async => query.cursor == null
        ? CustomerPage(
            items: [_customer('c-3'), _customer('c-2')],
            nextCursor: 'c-2',
          )
        : CustomerPage(items: [_customer('c-2'), _customer('c-1')]);

    await controller.loadInitial();
    await controller.loadMore();

    final state = container.read(customerDirectoryControllerProvider);
    expect(state.items.map((customer) => customer.id), ['c-3', 'c-2', 'c-1']);
    expect(state.hasMore, isFalse);
    expect(repo.queries.map((query) => query.cursor), [null, 'c-2']);
  });

  test('repeated loadMore is suppressed while a page is in flight', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    final pending = Completer<CustomerPage>();
    repo.listResult = (query) {
      if (query.cursor == null) {
        return Future.value(
          CustomerPage(items: [_customer('c-3')], nextCursor: 'c-3'),
        );
      }
      return pending.future;
    };

    await controller.loadInitial();
    final first = controller.loadMore();
    final second = controller.loadMore();
    pending.complete(const CustomerPage(items: []));
    await Future.wait([first, second]);

    expect(repo.queries, hasLength(2));
    expect(
      container.read(customerDirectoryControllerProvider).isLoadingMore,
      isFalse,
    );
  });

  test(
    'changing the credit filter resets pagination and rejects stale rows',
    () async {
      final container = newContainer();
      final controller = controllerOf(container);
      final stale = Completer<CustomerPage>();
      repo.listResult = (query) {
        if (query.creditState == CustomerCreditState.all) return stale.future;
        return Future.value(CustomerPage(items: [_customer('c-overdue')]));
      };

      final pending = controller.loadInitial();
      await Future<void>.delayed(Duration.zero);
      await controller.setCreditState(CustomerCreditState.overdue);
      stale.complete(CustomerPage(items: [_customer('c-stale')]));
      await pending;

      final state = container.read(customerDirectoryControllerProvider);
      expect(state.creditState, CustomerCreditState.overdue);
      expect(state.items.map((customer) => customer.id), ['c-overdue']);
    },
  );

  test('store change resets state and discards the old store load', () async {
    final container = newContainer();
    container.read(selectedStoreIdProvider.notifier).setStoreId('store-a');
    final controller = controllerOf(container);
    final delayed = Completer<CustomerPage>();
    repo.listResult = (_) => delayed.future;

    final pending = controller.loadInitial();
    await Future<void>.delayed(Duration.zero);

    container.read(selectedStoreIdProvider.notifier).setStoreId('store-b');
    final resetState = container.read(customerDirectoryControllerProvider);
    expect(resetState.storeId, 'store-b');
    expect(resetState.items, isEmpty);

    delayed.complete(CustomerPage(items: [_customer('c-1')]));
    await pending;

    final state = container.read(customerDirectoryControllerProvider);
    expect(state.storeId, 'store-b');
    expect(state.items, isEmpty);
  });

  test('errors surface inline and retry recovers', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    repo.listResult = (_) =>
        Future.error(const NetworkUnavailableException('offline'));

    await controller.loadInitial();

    var state = container.read(customerDirectoryControllerProvider);
    expect(state.isLoadingInitial, isFalse);
    expect(state.errorMessage, 'offline');
    expect(state.items, isEmpty);

    repo.listResult = (_) async => CustomerPage(items: [_customer('c-1')]);
    await controller.retry();

    state = container.read(customerDirectoryControllerProvider);
    expect(state.errorMessage, isNull);
    expect(state.items.map((customer) => customer.id), ['c-1']);
  });

  test('an empty page is an empty state, not an error', () async {
    final container = newContainer();
    final controller = controllerOf(container);
    repo.listResult = (_) async => const CustomerPage(items: []);

    await controller.loadInitial();

    final state = container.read(customerDirectoryControllerProvider);
    expect(state.isEmpty, isTrue);
    expect(state.isLoadingInitial, isFalse);
    expect(state.errorMessage, isNull);
    expect(state.hasMore, isFalse);
  });

  test('setSort issues a typed query with no cursor', () async {
    final container = newContainer();
    final controller = controllerOf(container);

    await controller.setSort(CustomerSort.nameAsc);

    final query = repo.queries.last;
    expect(query.sort, CustomerSort.nameAsc);
    expect(query.cursor, isNull);
    expect(
      container.read(customerDirectoryControllerProvider).hasActiveFilters,
      isFalse,
    );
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
    expect(controller.state.hasActiveFilters, isTrue);

    await tester.pump(const Duration(milliseconds: 299));
    expect(repo.queries, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(repo.queries, hasLength(1));
    expect(repo.queries.single.q, 'an');
  });
}

CustomerSummary _customer(String id) => CustomerSummary(
  id: id,
  phoneNumber: '+919876543210',
  displayName: 'Customer $id',
  outstandingCreditPaise: 0,
  outstandingBillCount: 0,
  overdueCreditPaise: 0,
  overdueBillCount: 0,
);

class _FakeCustomerRepository implements CustomerRepository {
  final List<CustomerDirectoryQuery> queries = [];
  Future<CustomerPage> Function(CustomerDirectoryQuery query)? listResult;

  @override
  Future<CustomerPage> listCustomers(CustomerDirectoryQuery query) {
    queries.add(query);
    return listResult?.call(query) ??
        Future.value(const CustomerPage(items: []));
  }

  @override
  Future<CustomerSummary> getCustomerSummary(String customerId) =>
      Future.error(UnimplementedError());

  @override
  Future<Customer?> lookupByPhone(String e164Phone) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
