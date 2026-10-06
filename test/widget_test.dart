import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/app.dart';

void main() {
  testWidgets('home navigation exposes inventory and billing destinations', (
    tester,
  ) async {
    await tester.pumpWidget(const UnknownApp());

    expect(find.text('Inventory'), findsWidgets);
    expect(find.text('Billing'), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(2));

    await tester.tap(find.text('Billing'));
    await tester.pumpAndSettle();

    expect(find.text('Billing workspace'), findsOneWidget);
  });
}
