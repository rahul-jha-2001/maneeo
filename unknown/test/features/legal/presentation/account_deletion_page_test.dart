import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/legal/presentation/account_deletion_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deleteButton = ValueKey('request-account-deletion');
  const confirmButton = ValueKey('confirm-delete-account');
  const errorNotice = ValueKey('account-deletion-error');

  /// Pushes the page over a host screen, so that popping it on success is
  /// observable.
  Future<void> pumpPage(
    WidgetTester tester, {
    required Future<void> Function() onDeleteAccount,
    String displayName = 'Test Owner',
  }) async {
    // A tall viewport keeps the whole screen (and its lazy list) built.
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AccountDeletionPage(
                      phoneNumber: '+919977636633',
                      displayName: displayName,
                      onDeleteAccount: onDeleteAccount,
                    ),
                  ),
                ),
                child: const Text('open-deletion-page'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-deletion-page'));
    await tester.pumpAndSettle();
  }

  Future<void> tapDeleteButton(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.byKey(deleteButton), 300);
    await tester.tap(find.byKey(deleteButton));
    await tester.pumpAndSettle();
  }

  /// Advances the frames the dialog dismissal, the deletion and the page pop
  /// need. `pumpAndSettle` is unusable here: the in-flight spinner animates
  /// until the page is gone.
  Future<void> settleDeletion(WidgetTester tester) async {
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('explains what is deleted, what is kept and the blocker', (
    tester,
  ) async {
    await pumpPage(tester, onDeleteAccount: () async {});

    for (final heading in const [
      'What is deleted',
      'What is kept',
      'Before you continue',
    ]) {
      await tester.scrollUntilVisible(find.text(heading), 300);
      expect(find.text(heading), findsOneWidget);
    }
    expect(find.textContaining('+919977636633'), findsOneWidget);
    expect(find.textContaining('transfer ownership'), findsOneWidget);
  });

  testWidgets('the confirmation can be dismissed without deleting anything', (
    tester,
  ) async {
    var deletions = 0;
    await pumpPage(tester, onDeleteAccount: () async => deletions++);

    await tapDeleteButton(tester);
    expect(find.text('Delete this account?'), findsOneWidget);

    await tester.tap(find.text('Keep my account'));
    await tester.pumpAndSettle();

    expect(deletions, 0);
    expect(find.text('Delete this account?'), findsNothing);
    expect(find.byKey(deleteButton), findsOneWidget);
  });

  testWidgets(
    'confirming deletes the account and returns to the previous screen',
    (tester) async {
      var deletions = 0;
      await pumpPage(tester, onDeleteAccount: () async => deletions++);

      await tapDeleteButton(tester);
      await tester.tap(find.byKey(confirmButton));
      await settleDeletion(tester);

      expect(deletions, 1);
      expect(find.byKey(deleteButton), findsNothing);
      expect(find.text('open-deletion-page'), findsOneWidget);
      expect(find.textContaining('were deleted'), findsOneWidget);
    },
  );

  testWidgets('the action is disabled while the deletion is in flight', (
    tester,
  ) async {
    final completer = Completer<void>();
    await pumpPage(tester, onDeleteAccount: () => completer.future);

    await tapDeleteButton(tester);
    await tester.tap(find.byKey(confirmButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byKey(deleteButton)).onPressed,
      isNull,
    );

    completer.complete();
    await settleDeletion(tester);

    expect(find.byKey(deleteButton), findsNothing);
  });

  testWidgets(
    'a refusal is explained, keeps the page open and names the shops',
    (tester) async {
      await pumpPage(
        tester,
        onDeleteAccount: () async =>
            throw const SoleStoreOwnerCannotDeleteAccountException(
              'You are the only owner of a shop that still has other staff.',
              ['Corner Store', 'Second Branch'],
            ),
      );

      await tapDeleteButton(tester);
      await tester.tap(find.byKey(confirmButton));
      await settleDeletion(tester);

      final notice = find.byKey(errorNotice);
      expect(notice, findsOneWidget);
      for (final fragment in const [
        'only owner',
        'Corner Store',
        'Second Branch',
      ]) {
        expect(
          find.descendant(of: notice, matching: find.textContaining(fragment)),
          findsOneWidget,
          reason: 'the refusal notice should mention "$fragment"',
        );
      }
      expect(find.byKey(deleteButton), findsOneWidget);

      // The refusal can be retried once the shop is sorted out.
      expect(
        tester.widget<FilledButton>(find.byKey(deleteButton)).onPressed,
        isNotNull,
      );
    },
  );
}
