import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/data/onboarding_preferences.dart';

class _SignedOutController extends SessionController {
  @override
  SessionState build() => const SessionSignedOut();
}

class _MemoryOnboardingPreferences implements OnboardingPreferences {
  _MemoryOnboardingPreferences({this.throwOnWrite = false});

  bool seen = false;
  final bool throwOnWrite;

  @override
  Future<bool> hasSeenWelcome() async => seen;

  @override
  Future<void> markWelcomeSeen() async {
    if (throwOnWrite) throw StateError('storage unavailable');
    seen = true;
  }
}

void main() {
  testWidgets('first signed-out launch shows Welcome, then remembers it', (
    tester,
  ) async {
    final preferences = _MemoryOnboardingPreferences();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionControllerProvider.overrideWith(_SignedOutController.new),
          onboardingPreferencesProvider.overrideWithValue(preferences),
        ],
        child: const UnknownApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your shop, organised.'), findsOneWidget);
    await tester.tap(find.text('Set up my store'));
    await tester.pumpAndSettle();

    expect(preferences.seen, isTrue);
    expect(find.text('Mobile number'), findsOneWidget);
  });

  testWidgets('preference write failure never blocks phone sign-in', (
    tester,
  ) async {
    final preferences = _MemoryOnboardingPreferences(throwOnWrite: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionControllerProvider.overrideWith(_SignedOutController.new),
          onboardingPreferencesProvider.overrideWithValue(preferences),
        ],
        child: const UnknownApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('I already have an account'));
    await tester.pumpAndSettle();

    expect(find.text('Mobile number'), findsOneWidget);
  });
}
