import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:unknown/features/scanner/presentation/camera_disclosure_gate.dart';

class _MemoryCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  _MemoryCameraDisclosurePreferences({
    this.acknowledged = false,
    this.throwOnRead = false,
  });

  bool acknowledged;
  final bool throwOnRead;

  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async {
    if (throwOnRead) throw StateError('storage unavailable');
    return acknowledged;
  }

  @override
  Future<void> markCameraDisclosureAcknowledged() async {
    acknowledged = true;
  }
}

Widget _host({
  required CameraDisclosurePreferences preferences,
  required Widget child,
  VoidCallback? onDeclined,
}) {
  return ProviderScope(
    overrides: [
      cameraDisclosurePreferencesProvider.overrideWithValue(preferences),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: CameraDisclosureGate(onDeclined: onDeclined, child: child),
      ),
    ),
  );
}

void main() {
  const exactDisclosure =
      'This app uses your camera to scan barcodes and product labels. '
      'Barcode scanning happens on your device. '
      'When you tap Suggest and on-device matching is unavailable, a '
      'cropped product image may be sent securely to your store service '
      'to find matches. '
      'The image is not added to your product catalog.';

  testWidgets('shows the exact four-sentence copy before building the camera', (
    tester,
  ) async {
    final preferences = _MemoryCameraDisclosurePreferences();
    await tester.pumpWidget(
      _host(preferences: preferences, child: const Text('camera surface')),
    );
    await tester.pumpAndSettle();

    expect(find.text(exactDisclosure), findsOneWidget);
    expect(find.text('camera surface'), findsNothing);
  });

  testWidgets('shows the disclosure and withholds the camera surface', (
    tester,
  ) async {
    final preferences = _MemoryCameraDisclosurePreferences();
    await tester.pumpWidget(
      _host(preferences: preferences, child: const Text('camera surface')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Camera access'), findsOneWidget);
    expect(find.text('Allow camera'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    // The widget that would start the camera is not built yet, so the system
    // permission prompt cannot have been triggered.
    expect(find.text('camera surface'), findsNothing);
  });

  testWidgets('acknowledging reveals the camera surface and is remembered', (
    tester,
  ) async {
    final preferences = _MemoryCameraDisclosurePreferences();
    await tester.pumpWidget(
      _host(preferences: preferences, child: const Text('camera surface')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Allow camera'));
    await tester.pumpAndSettle();

    expect(find.text('camera surface'), findsOneWidget);
    expect(find.text('Camera access'), findsNothing);
    expect(preferences.acknowledged, isTrue);
  });

  testWidgets('an acknowledged install goes straight to the camera surface', (
    tester,
  ) async {
    final preferences = _MemoryCameraDisclosurePreferences(acknowledged: true);
    await tester.pumpWidget(
      _host(preferences: preferences, child: const Text('camera surface')),
    );
    await tester.pumpAndSettle();

    expect(find.text('camera surface'), findsOneWidget);
    expect(find.text('Camera access'), findsNothing);
  });

  testWidgets('declining hides the disclosure and offers a way back', (
    tester,
  ) async {
    final preferences = _MemoryCameraDisclosurePreferences();
    await tester.pumpWidget(
      _host(preferences: preferences, child: const Text('camera surface')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(find.text('Camera is off'), findsOneWidget);
    expect(find.text('camera surface'), findsNothing);
    expect(find.text('Turn on camera'), findsOneWidget);
    expect(preferences.acknowledged, isFalse);

    await tester.tap(find.text('Turn on camera'));
    await tester.pumpAndSettle();

    expect(find.text('camera surface'), findsOneWidget);
    expect(preferences.acknowledged, isTrue);
  });

  testWidgets('declining invokes the callback so the host can adapt', (
    tester,
  ) async {
    var declined = false;
    final preferences = _MemoryCameraDisclosurePreferences();
    await tester.pumpWidget(
      _host(
        preferences: preferences,
        child: const Text('camera surface'),
        onDeclined: () => declined = true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(declined, isTrue);
  });

  testWidgets(
    'a storage failure still shows the disclosure rather than the camera',
    (tester) async {
      final preferences = _MemoryCameraDisclosurePreferences(throwOnRead: true);
      await tester.pumpWidget(
        _host(preferences: preferences, child: const Text('camera surface')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Camera access'), findsOneWidget);
      expect(find.text('camera surface'), findsNothing);
    },
  );

  testWidgets(
    'the condensed layout used by the inline scanner does not overflow',
    (tester) async {
      final preferences = _MemoryCameraDisclosurePreferences();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cameraDisclosurePreferencesProvider.overrideWithValue(preferences),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 180,
                width: 360,
                child: CameraDisclosureGate(child: Text('camera surface')),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Allow camera'), findsOneWidget);
    },
  );
}
