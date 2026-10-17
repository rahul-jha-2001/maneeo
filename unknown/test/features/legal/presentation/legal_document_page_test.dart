import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/legal/presentation/legal_document_page.dart';

void main() {
  // Loaded in a single test: `rootBundle` caches its future across tests, and a
  // future completed in one test's fake-async zone never resolves in the next.
  testWidgets('renders the bundled privacy policy with its real content', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LegalDocumentPage(
          title: 'Privacy policy',
          assetPath: LegalDocumentPage.privacyPolicyAsset,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);

    // The document is long, so each landmark is scrolled into view before it can
    // be asserted on, in document order.
    for (final landmark in const [
      'Who is responsible',
      'Data we collect',
      // The app collects customer names and phone numbers on behalf of shops,
      // so the shipped policy must actually say so rather than being a stub.
      'Customer name and phone number',
      'Your rights',
      'Children',
      'Contact',
    ]) {
      await tester.scrollUntilVisible(find.textContaining(landmark), 300);
      expect(find.textContaining(landmark), findsOneWidget);
    }
  });

  testWidgets('a missing document shows a recoverable error, not a crash', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LegalDocumentPage(
          title: 'Missing',
          assetPath: 'assets/legal/does_not_exist.md',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('This document could not be opened.'), findsOneWidget);
  });
}
