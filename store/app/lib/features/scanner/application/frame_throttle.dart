/// Decides whether a camera frame should be analysed, so the detector is called
/// at most once per [interval] instead of back to back on every frame.
///
/// Pure and clock-free: the caller passes the time, which keeps it testable and
/// lets it run before any per-frame allocation.
class FrameThrottle {
  FrameThrottle({this.interval = defaultInterval});

  /// About 9 frames per second: plenty for a barcode held in the aim window.
  static const defaultInterval = Duration(milliseconds: 110);

  final Duration interval;
  DateTime? _last;

  /// True (and the frame counts as analysed) when the first frame arrives or at
  /// least [interval] has passed since the last analysed one. A clock that went
  /// backwards restarts the window instead of blocking until it catches up.
  bool shouldProcess(DateTime now) {
    final last = _last;
    if (last == null ||
        now.isBefore(last) ||
        now.difference(last) >= interval) {
      _last = now;
      return true;
    }
    return false;
  }
}
