import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/auth/domain/store_type.dart';
import 'package:unknown/features/auth/presentation/widgets/store_type_sheet.dart';

void main() {
  testWidgets('store type sheet exposes all eight supported choices', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showStoreTypeSheet(context),
              child: const Text('Choose'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();

    for (final type in StoreType.values) {
      expect(find.text(type.label), findsOneWidget);
    }
  });
}
