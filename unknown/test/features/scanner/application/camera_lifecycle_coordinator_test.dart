import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/application/camera_failure.dart';
import 'package:unknown/features/scanner/application/camera_lifecycle_coordinator.dart';

class _Rig {
  final log = <String>[];
  final failures = <CameraFailure?>[];

  Completer<void>? startGate;
  Completer<void>? stopGate;
  Completer<void>? startBegun;
  Completer<void>? stopBegun;

  bool failNextStart = false;
  bool failNextStop = false;

  late final CameraLifecycleCoordinator coordinator =
      CameraLifecycleCoordinator(
        start: _start,
        stop: _stop,
        onFailure: failures.add,
      );

  Future<void> _start(CameraFailureSink report) async {
    log.add('start:begin');
    startBegun?.complete();
    startBegun = null;
    final gate = startGate;
    startGate = null;
    if (gate != null) await gate.future;
    if (failNextStart) {
      failNextStart = false;
      throw StateError('secret start');
    }
    log.add('start:end');
  }

  Future<void> _stop() async {
    log.add('stop:begin');
    stopBegun?.complete();
    stopBegun = null;
    final gate = stopGate;
    stopGate = null;
    if (gate != null) await gate.future;
    if (failNextStop) {
      failNextStop = false;
      throw StateError('secret stop');
    }
    log.add('stop:end');
  }
}

List<String> _begins(List<String> log) =>
    log.where((entry) => entry.endsWith(':begin')).toList();

void main() {
  test('serializes stop before the following start', () async {
    final rig = _Rig();
    expect(await rig.coordinator.setActive(true), isTrue);
    rig.log.clear();

    final stopBegun = Completer<void>();
    final stopGate = Completer<void>();
    rig.stopBegun = stopBegun;
    rig.stopGate = stopGate;

    final stopped = rig.coordinator.setActive(false);
    await stopBegun.future;
    final restarted = rig.coordinator.setActive(true);

    await pumpEventQueue();
    expect(rig.log, ['stop:begin']);

    stopGate.complete();
    // The stop succeeded, but it was superseded by the newer start request.
    expect(await stopped, isFalse);
    expect(await restarted, isTrue);
    expect(rig.log, ['stop:begin', 'stop:end', 'start:begin', 'start:end']);
  });

  test(
    'coalesces duplicate requests without restarting or double-stopping',
    () async {
      final rig = _Rig();

      final startGate = Completer<void>();
      rig.startGate = startGate;
      final firstStart = rig.coordinator.setActive(true);
      final duplicateStart = rig.coordinator.setActive(true);
      await pumpEventQueue();
      expect(_begins(rig.log), ['start:begin']);

      startGate.complete();
      expect(await firstStart, isTrue);
      expect(await duplicateStart, isTrue);
      expect(await rig.coordinator.setActive(true), isTrue);
      expect(_begins(rig.log), ['start:begin']);

      expect(await rig.coordinator.setActive(false), isTrue);
      expect(await rig.coordinator.setActive(false), isTrue);
      expect(_begins(rig.log), ['start:begin', 'stop:begin']);
    },
  );

  test('reports a failed start and returns false', () async {
    final rig = _Rig()..failNextStart = true;

    expect(await rig.coordinator.setActive(true), isFalse);

    expect(rig.failures, hasLength(1));
    final failure = rig.failures.single!;
    expect(failure.kind, CameraFailureKind.restartFailed);
    expect(failure.debugCause, isA<StateError>());
  });

  test('retry starts again and clears the failure after success', () async {
    final rig = _Rig()..failNextStart = true;

    expect(await rig.coordinator.setActive(true), isFalse);
    expect(rig.failures.single!.kind, CameraFailureKind.restartFailed);

    expect(await rig.coordinator.retry(), isTrue);

    expect(rig.failures.last, isNull);
    expect(_begins(rig.log), ['start:begin', 'start:begin']);
  });

  test('a successful stop does not clear a failed-start recovery', () async {
    final rig = _Rig()..failNextStart = true;

    expect(await rig.coordinator.setActive(true), isFalse);
    expect(rig.failures.single?.kind, CameraFailureKind.restartFailed);

    expect(await rig.coordinator.setActive(false), isTrue);

    expect(
      rig.failures,
      hasLength(1),
      reason: 'stopping is not evidence that the camera recovered',
    );
    expect(rig.failures.single?.kind, CameraFailureKind.restartFailed);
  });

  test('preserves a specific failure reported by the camera adapter', () async {
    final failures = <CameraFailure?>[];
    void report(CameraFailure? failure) => failures.add(failure);
    final coordinator = CameraLifecycleCoordinator(
      start: (report) async {
        report(const CameraFailure(CameraFailureKind.unavailable));
        throw StateError('no native cameras');
      },
      stop: () async {},
      onFailure: report,
    );

    expect(await coordinator.setActive(true), isFalse);

    expect(failures, hasLength(1));
    expect(failures.single?.kind, CameraFailureKind.unavailable);
  });

  test('reports a failed stop as unavailable', () async {
    final rig = _Rig();
    expect(await rig.coordinator.setActive(true), isTrue);

    rig.failNextStop = true;
    expect(await rig.coordinator.setActive(false), isFalse);

    expect(rig.failures.single!.kind, CameraFailureKind.unavailable);
  });

  test('discards a late start when a newer stop was requested', () async {
    final rig = _Rig();
    final startBegun = Completer<void>();
    final startGate = Completer<void>();
    rig.startBegun = startBegun;
    rig.startGate = startGate;

    final starting = rig.coordinator.setActive(true);
    await startBegun.future;
    final stopping = rig.coordinator.setActive(false);

    startGate.complete();

    expect(await starting, isFalse);
    expect(await stopping, isTrue);
    expect(rig.log, ['start:begin', 'start:end', 'stop:begin', 'stop:end']);
    expect(rig.failures, isEmpty);
  });

  test('discards a late start failure when a newer stop succeeds', () async {
    final rig = _Rig()..failNextStart = true;
    final startBegun = Completer<void>();
    final startGate = Completer<void>();
    rig.startBegun = startBegun;
    rig.startGate = startGate;

    final starting = rig.coordinator.setActive(true);
    await startBegun.future;
    final stopping = rig.coordinator.setActive(false);

    startGate.complete();

    expect(await starting, isFalse);
    expect(await stopping, isTrue);
    expect(rig.failures, isEmpty);
    expect(rig.log.last, 'stop:end');
  });

  test('retry does nothing when the last desired state was inactive', () async {
    final rig = _Rig();
    expect(await rig.coordinator.setActive(false), isTrue);
    rig.log.clear();

    expect(await rig.coordinator.retry(), isFalse);

    expect(rig.log, isEmpty);
    expect(rig.failures, isEmpty);
  });

  test('dispose stops once, is idempotent, and blocks later starts', () async {
    final rig = _Rig();
    expect(await rig.coordinator.setActive(true), isTrue);
    rig.log.clear();

    await rig.coordinator.dispose();
    await rig.coordinator.dispose();

    expect(rig.log, ['stop:begin', 'stop:end']);

    rig.log.clear();
    expect(await rig.coordinator.setActive(true), isFalse);
    expect(rig.log, isEmpty);
  });

  test('dispose invalidates an in-flight start and still stops', () async {
    final rig = _Rig();
    final startBegun = Completer<void>();
    final startGate = Completer<void>();
    rig.startBegun = startBegun;
    rig.startGate = startGate;

    final starting = rig.coordinator.setActive(true);
    await startBegun.future;
    final disposing = rig.coordinator.dispose();

    startGate.complete();

    expect(await starting, isFalse);
    await disposing;
    expect(rig.log, ['start:begin', 'start:end', 'stop:begin', 'stop:end']);
    expect(rig.failures, isEmpty);
  });
}
