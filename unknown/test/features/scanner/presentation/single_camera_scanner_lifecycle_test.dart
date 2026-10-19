import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/application/camera_failure.dart';
import 'package:unknown/features/scanner/application/camera_lifecycle_coordinator.dart';
import 'package:unknown/features/scanner/application/single_camera_controller.dart';
import 'package:unknown/features/scanner/presentation/single_camera_scanner.dart';

class _FakeLifecycle implements CameraLifecycle {
  final calls = <bool>[];
  final failures = <CameraFailure?>[];
  int retries = 0;
  int disposals = 0;
  bool result = true;
  Completer<bool>? pending;

  @override
  Future<bool> setActive(bool active) {
    calls.add(active);
    final gate = pending;
    if (gate != null) {
      pending = null;
      return gate.future;
    }
    return Future<bool>.value(result);
  }

  @override
  Future<bool> retry() async {
    retries++;
    return result;
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }
}

Widget _harness(
  _FakeLifecycle lifecycle, {
  CameraFailureSink? onCameraFailure,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SingleCameraScanner(
        controller: SingleCameraController(),
        onDetected: (_) async {},
        onObjectSteady: (_) {},
        lifecycle: lifecycle,
        onCameraFailure: onCameraFailure,
      ),
    ),
  );
}

void main() {
  testWidgets('paused and hidden request an inactive camera', (tester) async {
    final lifecycle = _FakeLifecycle();
    await tester.pumpWidget(_harness(lifecycle));
    await tester.pump();
    expect(lifecycle.calls, [true]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(lifecycle.calls.last, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(lifecycle.calls.last, isFalse);
    expect(lifecycle.calls.where((active) => active), hasLength(1));
  });

  testWidgets('resumed requests an active camera again', (tester) async {
    final lifecycle = _FakeLifecycle();
    await tester.pumpWidget(_harness(lifecycle));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(lifecycle.calls, [true, false, true]);
  });

  testWidgets('a failed restart renders the typed retry state', (tester) async {
    final lifecycle = _FakeLifecycle();
    final failures = <CameraFailure?>[];
    await tester.pumpWidget(_harness(lifecycle, onCameraFailure: failures.add));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    lifecycle.result = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('Camera did not restart'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(failures.single?.kind, CameraFailureKind.restartFailed);
  });

  testWidgets('a successful restart reports null after an earlier failure', (
    tester,
  ) async {
    final lifecycle = _FakeLifecycle();
    final failures = <CameraFailure?>[];
    await tester.pumpWidget(_harness(lifecycle, onCameraFailure: failures.add));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    lifecycle.result = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(failures.last?.kind, CameraFailureKind.restartFailed);

    lifecycle.result = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(failures.last, isNull);
    expect(find.text('Camera did not restart'), findsNothing);
  });

  testWidgets('tapping Try again asks the lifecycle to retry', (tester) async {
    final lifecycle = _FakeLifecycle();
    await tester.pumpWidget(_harness(lifecycle));
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    lifecycle.result = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);

    lifecycle.result = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(lifecycle.retries, 1);
    expect(find.text('Camera did not restart'), findsNothing);
  });

  testWidgets('dispose prevents a late start from updating the UI', (
    tester,
  ) async {
    final lifecycle = _FakeLifecycle();
    final gate = Completer<bool>();
    lifecycle.pending = gate;
    final failures = <CameraFailure?>[];

    await tester.pumpWidget(_harness(lifecycle, onCameraFailure: failures.add));
    await tester.pump();
    expect(lifecycle.calls, [true]);

    await tester.pumpWidget(const SizedBox());
    gate.complete(false);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(failures, isEmpty);
  });
}
