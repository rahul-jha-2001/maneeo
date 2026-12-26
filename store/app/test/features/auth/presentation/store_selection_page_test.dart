import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/auth/presentation/store_selection_page.dart';

class _FakeSessionController extends SessionController {
  _FakeSessionController({this.fail = false});

  final bool fail;
  String? selectedStoreId;

  @override
  SessionState build() => const SessionInitializing();

  @override
  Future<void> selectStore(String storeId) async {
    if (fail) throw StateError('cache clear failed');
    selectedStoreId = storeId;
  }
}

StoreMembershipSummary _store(String id, String name) => StoreMembershipSummary(
  storeId: id,
  storeName: name,
  isOwner: true,
  roles: const {'owner'},
  permissions: const {},
  membershipStatus: 'active',
  membershipVersion: 1,
  createdAt: DateTime.utc(2026),
);

void main() {
  final stores = [
    _store('store-a', 'Maneeo Demo Shop'),
    _store('store-b', 'TEST STORE'),
  ];

  // Home -> Profile -> Select Store, as the app opens it from the profile page.
  Future<void> openFromProfile(
    WidgetTester tester,
    _FakeSessionController controller,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionControllerProvider.overrideWith(() => controller)],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => Scaffold(
                      body: TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => StoreSelectionPage(stores: stores),
                          ),
                        ),
                        child: const Text('Switch store'),
                      ),
                    ),
                  ),
                ),
                child: const Text('Open profile'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch store'));
    await tester.pumpAndSettle();
  }

  testWidgets('choosing a store switches and returns to the home screen', (
    tester,
  ) async {
    final controller = _FakeSessionController();
    await openFromProfile(tester, controller);

    await tester.tap(find.text('TEST STORE'));
    await tester.pumpAndSettle();

    expect(controller.selectedStoreId, 'store-b');
    // Neither the store list nor the profile page (which holds the old store) remains.
    expect(find.text('Open profile'), findsOneWidget);
    expect(find.text('Switch store'), findsNothing);
    expect(find.text('TEST STORE'), findsNothing);
  });

  testWidgets('a failed switch stays on the store list and says so', (
    tester,
  ) async {
    final controller = _FakeSessionController(fail: true);
    await openFromProfile(tester, controller);

    await tester.tap(find.text('TEST STORE'));
    await tester.pumpAndSettle();

    expect(find.text("Couldn't switch store. Try again."), findsOneWidget);
    expect(find.text('TEST STORE'), findsOneWidget);
  });
}
