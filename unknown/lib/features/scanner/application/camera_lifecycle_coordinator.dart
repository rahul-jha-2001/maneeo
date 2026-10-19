import 'dart:async';

import 'camera_failure.dart';

// The public constructor keeps plugin-neutral parameter names (`start`, `stop`,
// `onFailure`); initializing formals would expose the private field names.
// ignore_for_file: prefer_initializing_formals

typedef CameraLifecycleAction = Future<void> Function();
typedef CameraLifecycleStartAction = Future<void> Function(
  CameraFailureSink report,
);
typedef CameraFailureSink = void Function(CameraFailure? failure);

abstract interface class CameraLifecycle {
  Future<bool> setActive(bool active);
  Future<bool> retry();
  Future<void> dispose();
}

/// Serializes native camera start/stop requests and discards stale results.
///
/// Every distinct requested state advances a generation. Transitions run one
/// after another on [_queue]; a transition publishes its outcome only while its
/// generation is still the newest one. A newer request therefore wins even if
/// the older native call finishes later.
final class CameraLifecycleCoordinator implements CameraLifecycle {
  CameraLifecycleCoordinator({
    required CameraLifecycleStartAction start,
    required CameraLifecycleAction stop,
    required CameraFailureSink onFailure,
  }) : _start = start,
       _stop = stop,
       _userOnFailure = onFailure;

  CameraFailureSink get _onFailure => (CameraFailure? failure) {
        _startReportedFailure = true;
        _userOnFailure(failure);
      };

  final CameraLifecycleStartAction _start;
  final CameraLifecycleAction _stop;
  final CameraFailureSink _userOnFailure;

  Future<void> _queue = Future<void>.value();
  Future<void>? _disposeFuture;

  _Transition? _latest;
  CameraFailure? _publishedFailure;
  bool? _desiredActive;
  bool _nativeActive = false;
  bool _nativeKnown = false;
  bool _disposed = false;
  int _generation = 0;
  int _pending = 0;
  bool _startReportedFailure = false;

  @override
  Future<bool> setActive(bool active) {
    if (_disposed) return Future.value(false);

    if (_desiredActive == active) {
      if (_pending > 0) {
        // Coalesce with the transition that is already queued or running.
        return _latest!.completer.future;
      }
      if (_nativeKnown && _nativeActive == active) {
        _clearFailure();
        return Future.value(true);
      }
      // The previous attempt failed; requesting the same state retries it.
    }

    final transition = _Transition(
      generation: ++_generation,
      active: active,
      completer: Completer<bool>(),
    );
    _desiredActive = active;
    _latest = transition;
    _pending++;
    _queue = _queue.then((_) => _run(transition));
    return transition.completer.future;
  }

  @override
  Future<bool> retry() {
    if (_disposed || _desiredActive != true) return Future.value(false);
    if (_pending == 0 && _nativeActive) {
      _clearFailure();
      return Future.value(true);
    }
    return setActive(true);
  }

  @override
  Future<void> dispose() {
    if (_disposed) return _disposeFuture!;

    _disposed = true;
    // Invalidate every in-flight or queued transition so no late completion
    // can publish success or failure.
    _generation++;
    final disposed = Completer<void>();
    _disposeFuture = disposed.future;
    _latest = null;

    _queue = _queue.then((_) async {
      try {
        await _stop();
      } on Object {
        // Disposal is best effort; no UI remains to recover from a failure.
      } finally {
        disposed.complete();
      }
    });
    return disposed.future;
  }

  Future<void> _run(_Transition transition) async {
    try {
      if (transition.active) {
        if (_disposed || transition.generation != _generation) {
          // A stale activation must never turn the camera back on.
          transition.completer.complete(false);
          return;
        }
        _startReportedFailure = false;
        try {
          await _start(_onFailure);
        } on Object catch (error) {
          _nativeActive = false;
          _nativeKnown = true;
          if (!_startReportedFailure) {
            _publishFailure(
              transition,
              CameraFailure(CameraFailureKind.restartFailed, debugCause: error),
            );
          }
          transition.completer.complete(false);
          return;
        }
        _nativeActive = true;
        _nativeKnown = true;
      } else {
        try {
          await _stop();
        } on Object catch (error) {
          // A stop that threw leaves the camera unusable for scanning; a later
          // start attempt must be allowed to recreate it.
          _nativeActive = false;
          _nativeKnown = true;
          _publishFailure(
            transition,
            CameraFailure(CameraFailureKind.unavailable, debugCause: error),
          );
          transition.completer.complete(false);
          return;
        }
        _nativeActive = false;
        _nativeKnown = true;
      }

      if (transition.generation == _generation && !_disposed) {
        if (transition.active) _clearFailure();
        transition.completer.complete(true);
      } else {
        transition.completer.complete(false);
      }
    } finally {
      _pending--;
    }
  }

  void _publishFailure(_Transition transition, CameraFailure failure) {
    if (transition.generation != _generation || _disposed) return;
    _publishedFailure = failure;
    _onFailure(failure);
  }

  void _clearFailure() {
    if (_publishedFailure == null) return;
    _publishedFailure = null;
    _onFailure(null);
  }
}

final class _Transition {
  _Transition({
    required this.generation,
    required this.active,
    required this.completer,
  });

  final int generation;
  final bool active;
  final Completer<bool> completer;
}
