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
  Widget appFor(
    _FakeSessionController controller, {
    TextScaler textScaler = TextScaler.noScaling,
  }) => ProviderScope(
    overrides: [sessionControllerProvider.overrideWith(() => controller)],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: const ProfileSetupPage(),
    ),
  );

  testWidgets('ProfileSetupPage enters name and submits', (tester) async {
    final controller = _FakeSessionController(
      initialState: const SessionNeedsProfile(phoneNumber: '+919977636633'),
    );

    await tester.pumpWidget(appFor(controller));

    expect(find.text('What should we call you?'), findsOneWidget);
    expect(find.byKey(profileNameInputKey), findsOneWidget);
    expect(find.byKey(submitProfileButtonKey), findsOneWidget);

    await tester.enterText(find.byKey(profileNameInputKey), 'Ramesh Patel');
    await tester.tap(find.byKey(submitProfileButtonKey));
    await tester.pump();

    expect(controller.submittedName, 'Ramesh Patel');
  });

  testWidgets('whitespace-only name is rejected locally', (tester) async {
    final controller = _FakeSessionController(
      initialState: const SessionNeedsProfile(phoneNumber: '+919977636633'),
    );
    await tester.pumpWidget(appFor(controller));

    await tester.enterText(find.byKey(profileNameInputKey), '   ');
    await tester.tap(find.byKey(submitProfileButtonKey));
    await tester.pump();

    expect(find.text('Enter your name to continue.'), findsOneWidget);
    expect(controller.submittedName, isNull);
  });

  testWidgets('name longer than 100 characters is rejected locally', (
    tester,
  ) async {
    final controller = _FakeSessionController(
      initialState: const SessionNeedsProfile(phoneNumber: '+919977636633'),
    );
    await tester.pumpWidget(appFor(controller));

    await tester.enterText(find.byKey(profileNameInputKey), 'a' * 101);
    await tester.tap(find.byKey(submitProfileButtonKey));
    await tester.pump();

    expect(find.text('Use 100 characters or fewer.'), findsOneWidget);
    expect(controller.submittedName, isNull);
  });

  testWidgets('name field exposes platform name autofill', (tester) async {
    final controller = _FakeSessionController(
      initialState: const SessionNeedsProfile(phoneNumber: '+919977636633'),
    );
    await tester.pumpWidget(appFor(controller));

    final field = tester.widget<TextField>(find.byKey(profileNameInputKey));
    expect(field.autofillHints, contains(AutofillHints.name));
    expect(field.textCapitalization, TextCapitalization.words);
  });

  testWidgets('profile form fits 360x640 at 200 percent text', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _FakeSessionController(
      initialState: const SessionNeedsProfile(phoneNumber: '+919977636633'),
    );

    await tester.pumpWidget(
      appFor(controller, textScaler: const TextScaler.linear(2)),
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(submitProfileButtonKey), findsOneWidget);
  });
}
