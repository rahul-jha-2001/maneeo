import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/features/scanner/application/scan_gate.dart';
import 'package:maneeo/features/scanner/application/scan_intake_coordinator.dart';

void main() {
  test('a distinct scan received while busy runs next, in order', () async {
    final firstGate = Completer<void>();
    final calls = <String>[];
    final coordinator = ScanIntakeCoordinator(
      onAccepted: (barcode) async {
        calls.add(barcode);
        if (barcode == 'A') await firstGate.future;
      },
      isEnabled: () => true,
    );

    final first = coordinator.submit('A');
    await coordinator.submit('B');
    expect(calls, ['A']);

    firstGate.complete();
    await first;

    expect(calls, ['A', 'B']);
  });

  test('repeated frames of the active barcode are ignored', () async {
    final firstGate = Completer<void>();
    final calls = <String>[];
    final coordinator = ScanIntakeCoordinator(
      onAccepted: (barcode) async {
        calls.add(barcode);
        if (barcode == 'A') await firstGate.future;
      },
      isEnabled: () => true,
    );

    final first = coordinator.submit('A');
    await coordinator.submit('A');
    await coordinator.submit(' A ');
    firstGate.complete();
    await first;

    expect(calls, ['A']);
  });

  test('a third distinct scan is dropped deliberately, never queued', () async {
    final firstGate = Completer<void>();
    final calls = <String>[];
    final dropped = <String>[];
    final coordinator = ScanIntakeCoordinator(
      onAccepted: (barcode) async {
        calls.add(barcode);
        if (barcode == 'A') await firstGate.future;
      },
      isEnabled: () => true,
      onDropped: dropped.add,
    );

    final first = coordinator.submit('A');
    await coordinator.submit('B');
    await coordinator.submit('C');

    expect(dropped, ['C']);

    firstGate.complete();
    await first;

    expect(calls, ['A', 'B']);
  });

  test('blank and whitespace barcodes are ignored', () async {
    final calls = <String>[];
    final coordinator = ScanIntakeCoordinator(
      onAccepted: (barcode) async => calls.add(barcode),
      isEnabled: () => true,
    );

    await coordinator.submit('');
    await coordinator.submit('   ');
    await coordinator.submit('\t\n');

    expect(calls, isEmpty);
  });

  test(
    'a rejected scan stays silent and the next accepted scan runs',
    () async {
      final calls = <String>[];
      final dropped = <String>[];
      final coordinator = ScanIntakeCoordinator(
        onAccepted: (barcode) async => calls.add(barcode),
        isEnabled: () => true,
        acceptsBarcode: (barcode) => barcode.startsWith('890'),
        onDropped: dropped.add,
      );

      await coordinator.submit('4006381333931');
      await coordinator.submit('8901234567890');

      expect(calls, ['8901234567890']);
      expect(dropped, isEmpty);
    },
  );

  test(
    'disabling analysis before the active scan completes drops pending',
    () async {
      final firstGate = Completer<void>();
      var enabled = true;
      final calls = <String>[];
      final dropped = <String>[];
      final coordinator = ScanIntakeCoordinator(
        onAccepted: (barcode) async {
          calls.add(barcode);
          if (barcode == 'A') await firstGate.future;
        },
        isEnabled: () => enabled,
        onDropped: dropped.add,
      );

      final first = coordinator.submit('A');
      await coordinator.submit('B');
      enabled = false;
      firstGate.complete();
      await first;

      expect(calls, ['A']);
      expect(dropped, ['B']);
    },
  );

  test(
    'an exception in the active scan releases the slot and runs pending',
    () async {
      final firstGate = Completer<void>();
      final calls = <String>[];
      final coordinator = ScanIntakeCoordinator(
        onAccepted: (barcode) async {
          calls.add(barcode);
          if (barcode == 'A') await firstGate.future;
        },
        isEnabled: () => true,
      );

      final first = coordinator.submit('A');
      await coordinator.submit('B');
      firstGate.completeError(StateError('boom'));

      await expectLater(first, throwsA(isA<StateError>()));
      expect(calls, ['A', 'B']);

      // The coordinator is not permanently busy after the failure.
      await coordinator.submit('C');
      expect(calls, ['A', 'B', 'C']);
    },
  );

  test('clear discards pending work and never starts it', () async {
    final firstGate = Completer<void>();
    final calls = <String>[];
    final coordinator = ScanIntakeCoordinator(
      onAccepted: (barcode) async {
        calls.add(barcode);
        if (barcode == 'A') await firstGate.future;
      },
      isEnabled: () => true,
    );

    final first = coordinator.submit('A');
    await coordinator.submit('B');
    coordinator.clear();
    firstGate.complete();
    await first;

    // Let any microtask that could have dispatched B run.
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['A']);
  });

  test(
    'the ScanGate still debounces the same barcode after completion',
    () async {
      final calls = <String>[];
      final coordinator = ScanIntakeCoordinator(
        onAccepted: (barcode) async => calls.add(barcode),
        isEnabled: () => true,
        gate: ScanGate(debounceWindow: const Duration(minutes: 1)),
      );

      await coordinator.submit('A');
      await coordinator.submit('A');

      expect(calls, ['A']);
    },
  );

  test('busy admission happens before the gate so a pending scan is not locked out', () async {
    final firstGate = Completer<void>();
    final calls = <String>[];
    final coordinator = ScanIntakeCoordinator(
      onAccepted: (barcode) async {
        calls.add(barcode);
        if (barcode == 'A') await firstGate.future;
      },
      isEnabled: () => true,
      gate: ScanGate(debounceWindow: const Duration(minutes: 1)),
    );

    final first = coordinator.submit('A');
    // B is seen only while the mutation is busy; the gate never locks it out.
    await coordinator.submit('B');
    firstGate.complete();
    await first;

    expect(calls, ['A', 'B']);
  });
}
