final class ScanGate {
  ScanGate({Duration? coolOffDuration, Duration? debounceWindow})
    : coolOffDuration =
          coolOffDuration ??
          debounceWindow ??
          const Duration(milliseconds: 1500);

  final Duration coolOffDuration;
  String? _lockedValue;
  DateTime? _lastSeenAt;

  bool accept(String value, DateTime detectedAt) {
    final normalized = value.trim();
    if (normalized.isEmpty) return false;

    final locked = _lockedValue;
    final lastSeen = _lastSeenAt;

    if (locked != null && locked == normalized && lastSeen != null) {
      if (detectedAt.isBefore(lastSeen)) return false;

      final elapsed = detectedAt.difference(lastSeen);
      _lastSeenAt = detectedAt;
      if (elapsed < coolOffDuration) {
        return false;
      }
    }

    _lockedValue = normalized;
    _lastSeenAt = detectedAt;
    return true;
  }

  void reset() {
    _lockedValue = null;
    _lastSeenAt = null;
  }
}
