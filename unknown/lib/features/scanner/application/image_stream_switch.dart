import 'dart:async';

/// Turns the camera image stream on and off without races.
///
/// Callers say what they want with [request]; calls are serialised, repeated
/// requests for the current state do nothing, and a burst of flip-flops ends in
/// the last requested state (each await re-checks the latest request). A
/// failing start or stop is reported through [onError] and leaves the switch in
/// its previous state, so a later request tries again. After [dispose] it never
/// starts the stream again.
class ImageStreamSwitch {
  ImageStreamSwitch({required this.start, required this.stop, this.onError});

  final Future<void> Function() start;
  final Future<void> Function() stop;
  final void Function(Object error, StackTrace stack)? onError;

  bool _running = false;
  bool _wanted = false;
  bool _disposed = false;
  bool _pumping = false;
  Future<void> _pump = Future.value();

  /// Whether the stream is currently believed to be running.
  bool get running => _running;

  /// True once settled when the stream is wanted but could not be started
  /// (a failed start). False when it is intentionally off, running, or
  /// disposed.
  bool get startFailed => !_disposed && _wanted && !_running && !_pumping;

  /// Asks for the stream to be on or off. Completes when the switch has
  /// settled (including toggles requested while it was working).
  Future<void> request({required bool on}) {
    if (_disposed) return Future.value();
    _wanted = on;
    if (!_pumping) {
      _pumping = true;
      _pump = _run();
    }
    return _pump;
  }

  Future<void> _run() async {
    try {
      while (!_disposed && _wanted != _running) {
        final target = _wanted;
        try {
          await (target ? start() : stop());
          _running = target;
        } on Object catch (error, stack) {
          onError?.call(error, stack);
          return;
        }
      }
    } finally {
      _pumping = false;
    }
  }

  /// Stops any further starts. The owner releases the camera itself.
  void dispose() {
    _disposed = true;
    _wanted = false;
  }
}
