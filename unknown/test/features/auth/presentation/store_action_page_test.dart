import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/auth/domain/store_type.dart';
import 'package:unknown/features/auth/presentation/store_action_page.dart';

class _FakeStoreActionSessionController extends SessionController {
  _FakeStoreActionSessionController({required this.initialState});

  final SessionState initialState;
  String? createdStoreName;
  String? requestedJoinCode;

  @override
  SessionState build() => initialState;

  @override
  Future<void> createStore(String storeName, StoreType storeType) async {
    createdStoreName = storeName;
  }

  @override
  Future<void> submitAccessRequest(String joinCode) async {
    requestedJoinCode = joinCode;
  }
}

void main() {
  final testUser = UserProfile(
    id: 'u-1',
    firebaseUid: 'fb-1',
    phoneNumber: '+919977636633',
    displayName: 'Aarav Kumar',
    isActive: true,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  testWidgets('StoreActionPage switches between create and join store', (
    tester,
  ) async {
    final controller = _FakeStoreActionSessionController(
      initialState: SessionNeedsStoreAction(user: testUser),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionControllerProvider.overrideWith(() => controller)],
        child: const MaterialApp(home: StoreActionPage()),
      ),
    );

    expect(find.text('Welcome, Aarav Kumar!'), findsOneWidget);
    expect(find.byKey(createStoreOptionKey), findsOneWidget);
    expect(find.byKey(joinStoreOptionKey), findsOneWidget);

    // Initial tab is Create Store
    expect(find.byKey(storeNameInputKey), findsOneWidget);
    expect(find.byKey(submitCreateStoreButtonKey), findsOneWidget);

    // Submit Create Store
    await tester.enterText(find.byKey(storeNameInputKey), 'Aarav Supermart');
    await tester.tap(find.byKey(submitCreateStoreButtonKey));
    await tester.pump();

    expect(controller.createdStoreName, 'Aarav Supermart');

    // Switch to Join Store
    await tester.tap(find.byKey(joinStoreOptionKey));
    await tester.pumpAndSettle();

    expect(find.byKey(joinCodeInputKey), findsOneWidget);
    expect(find.byKey(submitJoinCodeButtonKey), findsOneWidget);

    // Enter join code and submit
    await tester.enterText(find.byKey(joinCodeInputKey), '7k3m9q');
    await tester.tap(find.byKey(submitJoinCodeButtonKey));
    await tester.pump();

    expect(controller.requestedJoinCode, '7K3M9Q');
  });
}
