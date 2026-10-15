import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/auth/domain/store_type.dart';
import 'package:unknown/features/auth/presentation/pending_approval_page.dart';

class _FakePendingSessionController extends SessionController {
  _FakePendingSessionController({required this.initialState});

  final SessionState initialState;
  var refreshCount = 0;
  String? createdStoreName;

  @override
  SessionState build() => initialState;

  @override
  Future<void> refreshPendingRequests() async {
    refreshCount++;
  }

  @override
  Future<void> createStore(String storeName, StoreType storeType) async {
    createdStoreName = storeName;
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

  final testPendingRequests = [
    PendingAccessRequestSummary(
      id: 'req-1',
      storeName: 'Flagship Kirana',
      status: 'pending',
      version: 1,
      requestedAt: DateTime.now(),
    ),
  ];

  testWidgets(
    'PendingApprovalPage renders requests, triggers refresh, and allows store creation',
    (tester) async {
      final controller = _FakePendingSessionController(
        initialState: SessionPendingApproval(
          user: testUser,
          pendingRequests: testPendingRequests,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sessionControllerProvider.overrideWith(() => controller)],
          child: MaterialApp(
            home: PendingApprovalPage(
              user: testUser,
              pendingRequests: testPendingRequests,
            ),
          ),
        ),
      );

      expect(find.text('Access Pending Approval'), findsOneWidget);
      expect(find.text('Flagship Kirana'), findsOneWidget);
      expect(find.byKey(refreshPendingRequestsButtonKey), findsOneWidget);
      expect(find.byKey(createStoreFromPendingButtonKey), findsOneWidget);

      // Trigger refresh
      await tester.tap(find.byKey(refreshPendingRequestsButtonKey));
      await tester.pump();
      expect(controller.refreshCount, 1);

      // Open Create Store dialog
      await tester.tap(find.byKey(createStoreFromPendingButtonKey));
      await tester.pumpAndSettle();

      expect(find.text('Create Store'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'My Own Store');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(controller.createdStoreName, 'My Own Store');
    },
  );
}
