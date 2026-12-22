import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/app.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/auth/presentation/welcome_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A signed-in owner whose sign-out only flips the state, the way the real
/// controller ends its sign-out.
class _SignedInController extends SessionController {
  @override
  SessionState build() {
    final store = StoreMembershipSummary(
      storeId: 's1',
      storeName: 'Test Store',
      isOwner: true,
      roles: const {},
      permissions: const {},
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: DateTime(2026),
    );
    return SessionReady(
      user: UserProfile(
        id: 'u1',
        firebaseUid: 'fb1',
        phoneNumber: '+919999999999',
        displayName: 'Owner',
        isActive: true,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      selectedStore: store,
      allStores: [store],
    );
  }

  @override
  Future<void> signOut() async {
    state = const SessionSignedOut();
  }
}

void main() {
  testWidgets(
    'signing out closes every screen opened on top and shows the signed-out root',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer(
        overrides: [
          sessionControllerProvider.overrideWith(_SignedInController.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ManeeoApp(),
        ),
      );
      await tester.pump();

      // Stand-ins for Profile and a dialog opened on top of it.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('screen on top')),
        ),
      );
      await tester.pumpAndSettle();
      showDialog<void>(
        context: tester.element(find.text('screen on top')),
        builder: (_) => const AlertDialog(content: Text('dialog on top')),
      );
      await tester.pumpAndSettle();
      expect(find.text('dialog on top'), findsOneWidget);

      await container.read(sessionControllerProvider.notifier).signOut();
      await tester.pumpAndSettle();

      expect(find.text('dialog on top'), findsNothing);
      expect(find.text('screen on top'), findsNothing);
      expect(find.byType(SignedOutWelcomeGate), findsOneWidget);
    },
  );
}
