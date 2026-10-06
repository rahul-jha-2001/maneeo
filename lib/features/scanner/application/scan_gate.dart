final class ScanGate {
  ScanGate({this.debounceWindow = const Duration(seconds: 1)});

  final Duration debounceWindow;
  String? _lastValue;
  DateTime? _lastAcceptedAt;

  bool accept(String value, DateTime detectedAt) {
    final normalized = value.trim();
    if (normalized.isEmpty) return false;

    final previousTime = _lastAcceptedAt;
    if (_lastValue == normalized && previousTime != null) {
      final elapsed = detectedAt.difference(previousTime);
      if (elapsed < debounceWindow) return false;
    }

    _lastValue = normalized;
    _lastAcceptedAt = detectedAt;
    return true;
  }

  void reset() {
    _lastValue = null;
    _lastAcceptedAt = null;
  }
}
