/// What one camera frame produced.
sealed class FrameOutcome {
  const FrameOutcome();
}

final class BarcodeFound extends FrameOutcome {
  const BarcodeFound(this.value);
  final String value;
}

/// An object has stayed in view with no barcode: time to suggest products.
final class ObjectSteady extends FrameOutcome {
  const ObjectSteady();
}

final class NothingNew extends FrameOutcome {
  const NothingNew();
}

/// Decides, frame by frame, between "read a barcode" and "suggest products".
///
/// Barcodes always win: every frame is scanned for one first, and object
/// detection only runs on frames without a barcode, only once nothing was read
/// for [quietBeforeObject], and only on every [objectEveryNthFrame]th frame so
/// the phone is not running two models at full rate all day.
///
/// [ObjectSteady] fires once per object: an object must be seen for
/// [steadyFor] and then must leave view for [lostAfter] before it can fire again.
class ScanFramePipeline<F> {
  ScanFramePipeline({
    required this.readBarcode,
    this.hasObject,
    DateTime Function()? clock,
    this.steadyFor = const Duration(seconds: 1),
    this.quietBeforeObject = const Duration(seconds: 1),
    this.lostAfter = const Duration(seconds: 2),
    this.objectEveryNthFrame = 3,
  }) : _clock = clock ?? DateTime.now;

  final Future<String?> Function(F frame) readBarcode;

  /// Null runs barcode-only: object detection is never attempted.
  final Future<bool> Function(F frame)? hasObject;
  final DateTime Function() _clock;
  final Duration steadyFor;
  final Duration quietBeforeObject;
  final Duration lostAfter;
  final int objectEveryNthFrame;

  DateTime? _lastBarcodeAt;
  DateTime? _objectSince;
  DateTime? _lastObjectAt;
  bool _fired = false;
  int _framesSinceObjectCheck = 0;

  Future<FrameOutcome> process(F frame) async {
    final value = await readBarcode(frame);
    final now = _clock();
    final detectObject = hasObject;
    if (value != null) {
      _lastBarcodeAt = now;
      _resetObject();
      return BarcodeFound(value);
    }
    if (detectObject == null) return const NothingNew();

    final lastBarcode = _lastBarcodeAt;
    if (lastBarcode != null &&
        now.difference(lastBarcode) < quietBeforeObject) {
      return const NothingNew();
    }
    _framesSinceObjectCheck++;
    if (_framesSinceObjectCheck < objectEveryNthFrame) {
      return const NothingNew();
    }
    _framesSinceObjectCheck = 0;

    final has = await detectObject(frame);
    final seenAt = _clock();
    if (has) {
      _lastObjectAt = seenAt;
      _objectSince ??= seenAt;
      if (!_fired && seenAt.difference(_objectSince!) >= steadyFor) {
        _fired = true;
        return const ObjectSteady();
      }
    } else {
      final last = _lastObjectAt;
      if (last != null && seenAt.difference(last) > lostAfter) _resetObject();
    }
    return const NothingNew();
  }

  void _resetObject() {
    _objectSince = null;
    _lastObjectAt = null;
    _fired = false;
  }
}
