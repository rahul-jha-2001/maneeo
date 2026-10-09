import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/presentation/profile_setup_page.dart';

class _FakeSessionController extends SessionController {
  _FakeSessionController({required this.initialState});

  final SessionState initialState;
  String? submittedName;

  @override
  SessionState build() => initialState;

  @override
  Future<void> submitProfile(String displayName) async {
    submittedName = displayName;
  }
}

void main() {
  testWidgets('ProfileSetupPage enters name and submits', (tester) async {
    final controller = _FakeSessionController(
      initialState: const SessionNeedsProfile(phoneNumber: '+919977636633'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionControllerProvider.overrideWith(() => controller)],
        child: const MaterialApp(home: ProfileSetupPage()),
      ),
    );

    expect(find.text('What should we call you?'), findsOneWidget);
    expect(find.byKey(profileNameInputKey), findsOneWidget);
    expect(find.byKey(submitProfileButtonKey), findsOneWidget);

    await tester.enterText(find.byKey(profileNameInputKey), 'Ramesh Patel');
    await tester.tap(find.byKey(submitProfileButtonKey));
    await tester.pump();

    expect(controller.submittedName, 'Ramesh Patel');
  });
}
