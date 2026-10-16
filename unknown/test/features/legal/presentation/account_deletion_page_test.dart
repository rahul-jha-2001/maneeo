import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/legal/presentation/account_deletion_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deleteButton = ValueKey('request-account-deletion');

  Widget host({
    required Future<void> Function() onSignOut,
    String displayName = 'Test Owner',
  }) {
    return MaterialApp(
      home: AccountDeletionPage(
        phoneNumber: '+919977636633',
        displayName: displayName,
        onSignOut: onSignOut,
      ),
    );
  }

  /// The screen is long; the destructive action sits below the fold.
  Future<void> tapDeleteButton(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.byKey(deleteButton), 300);
    await tester.tap(find.byKey(deleteButton));
    await tester.pumpAndSettle();
  }

  testWidgets('explains what is deleted, what is kept and the blocker', (
    tester,
  ) async {
    await tester.pumpWidget(host(onSignOut: () async {}));

    for (final heading in const [
      'What is deleted',
      'What is kept',
      'Before you continue',
    ]) {
      await tester.scrollUntilVisible(find.text(heading), 300);
      expect(find.text(heading), findsOneWidget);
    }
    expect(find.textContaining('+919977636633'), findsOneWidget);
  });

  testWidgets(
    'the confirmation can be dismissed without signing the user out',
    (tester) async {
      var signedOut = false;
      await tester.pumpWidget(host(onSignOut: () async => signedOut = true));

      await tapDeleteButton(tester);
      expect(find.text('Delete this account?'), findsOneWidget);

      await tester.tap(find.text('Keep my account'));
      await tester.pumpAndSettle();

      expect(signedOut, isFalse);
      expect(find.text('Delete this account?'), findsNothing);
    },
  );

  testWidgets('confirming copies a sendable request and signs the user out', (
    tester,
  ) async {
    final clipboardWrites = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardWrites.add(
            (call.arguments as Map<Object?, Object?>)['text']! as String,
          );
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    var signedOut = false;
    await tester.pumpWidget(host(onSignOut: () async => signedOut = true));

    await tapDeleteButton(tester);
    await tester.tap(find.byKey(const ValueKey('confirm-delete-account')));
    await tester.pumpAndSettle();

    expect(signedOut, isTrue);
    expect(clipboardWrites, hasLength(1));
    final request = clipboardWrites.single;
    expect(request, contains('Account deletion request'));
    expect(request, contains('Test Owner'));
    expect(request, contains('+919977636633'));
  });
}
