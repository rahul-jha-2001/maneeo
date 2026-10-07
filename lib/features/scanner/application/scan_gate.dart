final class ScanGate {
  ScanGate({this.debounceWindow = const Duration(seconds: 1)});

  final Duration debounceWindow;
  String? _lastValue;

  bool accept(String value, DateTime detectedAt) {
    final normalized = value.trim();
    if (normalized.isEmpty) return false;

    if (_lastValue == normalized) return false;

    _lastValue = normalized;
    return true;
  }

  void reset() {
    _lastValue = null;
  }
}
