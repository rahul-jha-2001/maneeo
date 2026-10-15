import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/auth/presentation/welcome_page.dart';

void main() {
  testWidgets('Welcome presents the approved promise and both entry actions', (
    tester,
  ) async {
    var continues = 0;
    await tester.pumpWidget(
      MaterialApp(home: WelcomePage(onContinue: () => continues += 1)),
    );

    expect(find.text('Your shop, organised.'), findsOneWidget);
    expect(
      find.text('Inventory, billing and your daily shop work in one place.'),
      findsOneWidget,
    );
    expect(
      find.text('Bill faster · Know your stock · Manage your team'),
      findsOneWidget,
    );

    await tester.tap(find.text('Set up my store'));
    await tester.pump();
    expect(continues, 1);

    await tester.tap(find.text('I already have an account'));
    await tester.pump();
    expect(continues, 2);
  });

  testWidgets('Welcome fits a compact screen at 200 percent text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: MaterialApp(home: WelcomePage(onContinue: () {})),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Set up my store'), findsOneWidget);
  });
}
