import 'package:maneeo/features/scanner/application/scan_gate.dart';

/// Handles one accepted barcode. The scanner awaits this before it admits the
/// next scan.
typedef AsyncBarcodeHandler = Future<void> Function(String barcode);

/// Admits barcode detections with at most one active and one pending scan.
///
/// The queue is deliberately bounded: a distinct barcode arriving while the
/// active scan runs is retained once; anything else arriving before a pending
/// slot is free is dropped and reported through [onDropped]. [ScanGate] still
/// handles same-code debounce and cool-off, but busy admission happens first so
/// a barcode seen during a billing mutation is not locked out by the gate.
final class ScanIntakeCoordinator {
  ScanIntakeCoordinator({
    required AsyncBarcodeHandler onAccepted,
    required bool Function() isEnabled,
    bool Function(String barcode)? acceptsBarcode,
    ScanGate? gate,
    void Function(String barcode)? onDropped,
  }) : this._(
         onAccepted,
         isEnabled,
         acceptsBarcode ?? _acceptAnyBarcode,
         gate ?? ScanGate(),
         onDropped,
       );

  ScanIntakeCoordinator._(
    this._onAccepted,
    this._isEnabled,
    this._acceptsBarcode,
    this._gate,
    this._onDropped,
  );

  final AsyncBarcodeHandler _onAccepted;
  final bool Function() _isEnabled;
  final bool Function(String barcode) _acceptsBarcode;
  final ScanGate _gate;
  final void Function(String barcode)? _onDropped;

  bool _busy = false;
  String? _active;
  String? _pending;

  /// Submits a detection from a camera frame or frame callback.
  ///
  /// Blank values are ignored. While another scan is active, a distinct value
  /// occupies the single pending slot and returns immediately. Otherwise the
  /// value runs through [ScanGate] and is awaited. The returned future completes
  /// after any retained pending scan has also finished, so callers can observe
  /// the whole short burst when they choose to await.
  Future<void> submit(String rawBarcode) async {
    final value = rawBarcode.trim();
    if (value.isEmpty) return;
    if (!_acceptsBarcode(value)) return;

    if (_busy) {
      if (value == _active || value == _pending) return;
      if (!_isEnabled()) return;
      if (_pending != null) {
        _onDropped?.call(value);
        return;
      }
      _pending = value;
      return;
    }

    if (!_isEnabled()) return;
    if (!_gate.accept(value, DateTime.now().toUtc())) return;

    try {
      await _dispatch(value);
    } finally {
      // An exception still releases the slot and lets a retained scan run.
      await _drainPending();
    }
  }

  /// Discards pending work, for example when analysis is disabled or the
  /// scanner widget is disposed.
  ///
  /// A running callback cannot be cancelled; [clear] only guarantees that a
  /// pending barcode will not start afterwards. When the active callback
  /// finishes, any pending value captured before this call is gone.
  void clear() {
    _pending = null;
  }

  Future<void> _dispatch(String value) async {
    _busy = true;
    _active = value;
    try {
      await _onAccepted(value);
    } finally {
      _busy = false;
      _active = null;
    }
  }

  Future<void> _drainPending() async {
    while (true) {
      final next = _pending;
      if (next == null) return;
      _pending = null;

      if (!_isEnabled()) {
        _onDropped?.call(next);
        continue;
      }
      if (!_gate.accept(next, DateTime.now().toUtc())) {
        continue;
      }

      try {
        await _dispatch(next);
      } on Object {
        // No caller awaits a pending dispatch. The slot was released in
        // _dispatch's finally; keep the intake usable for later scans.
      }
    }
  }
}

bool _acceptAnyBarcode(String _) => true;
