import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/auth/domain/store_type.dart';
import 'package:unknown/features/auth/presentation/store_action_page.dart';

class _FakeController extends SessionController {
  _FakeController(this.initialState);

  final SessionState initialState;
  String? createdName;
  StoreType? createdType;
  String? joinCode;

  @override
  SessionState build() => initialState;

  @override
  Future<void> createStore(String storeName, StoreType storeType) async {
    createdName = storeName;
    createdType = storeType;
  }

  @override
  Future<void> submitAccessRequest(String code) async => joinCode = code;
}

void main() {
  final user = UserProfile(
    id: 'u-1',
    firebaseUid: 'fb-1',
    phoneNumber: '+919977636633',
    displayName: 'Aarav Kumar',
    isActive: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  Widget appFor(
    _FakeController controller, {
    TextScaler textScaler = TextScaler.noScaling,
  }) => ProviderScope(
    overrides: [sessionControllerProvider.overrideWith(() => controller)],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      ),
      home: const StoreActionPage(),
    ),
  );

  testWidgets('owner chooses a focused create path and required store type', (
    tester,
  ) async {
    final controller = _FakeController(SessionNeedsStoreAction(user: user));
    await tester.pumpWidget(appFor(controller));

    expect(find.text('How will you use the app?'), findsOneWidget);
    await tester.tap(find.byKey(createStoreOptionKey));
    await tester.pumpAndSettle();
    expect(find.text('Tell us about your store'), findsOneWidget);

    await tester.enterText(find.byKey(storeNameInputKey), 'Aarav Supermart');
    await tester.tap(find.byKey(storeTypeSelectorKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kirana / Grocery'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(submitCreateStoreButtonKey));
    await tester.pump();

    expect(controller.createdName, 'Aarav Supermart');
    expect(controller.createdType, StoreType.kiranaGrocery);
  });

  testWidgets('staff join path never asks for store type', (tester) async {
    final controller = _FakeController(SessionNeedsStoreAction(user: user));
    await tester.pumpWidget(appFor(controller));

    await tester.tap(find.byKey(joinStoreOptionKey));
    await tester.pumpAndSettle();
    expect(find.byKey(storeTypeSelectorKey), findsNothing);
    await tester.enterText(find.byKey(joinCodeInputKey), '7k3m9q');
    await tester.pump();
    await tester.tap(find.byKey(submitJoinCodeButtonKey));
    await tester.pump();
    expect(controller.joinCode, '7K3M9Q');
  });

  testWidgets('back returns to path choice without losing typed values', (
    tester,
  ) async {
    final controller = _FakeController(SessionNeedsStoreAction(user: user));
    await tester.pumpWidget(appFor(controller));
    await tester.tap(find.byKey(createStoreOptionKey));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(storeNameInputKey), 'Saved Name');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(createStoreOptionKey));
    await tester.pumpAndSettle();
    expect(find.text('Saved Name'), findsOneWidget);
  });

  testWidgets('path choice remains usable at 360x640 and 200 percent text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _FakeController(SessionNeedsStoreAction(user: user));

    await tester.pumpWidget(
      appFor(controller, textScaler: const TextScaler.linear(2)),
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(createStoreOptionKey), findsOneWidget);
    expect(find.byKey(joinStoreOptionKey), findsOneWidget);
  });
}
