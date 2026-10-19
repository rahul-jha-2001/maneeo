import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/application/scan_frame_pipeline.dart';

/// Frames are `(barcode, object)` pairs; the clock advances 125 ms per frame.
typedef _Frame = ({String? barcode, bool object});

const _none = (barcode: null, object: false);
const _object = (barcode: null, object: true);
const _barcode = (barcode: '8901', object: false);

class _Rig {
  _Rig({this.nth = 1}) {
    pipeline = ScanFramePipeline<_Frame>(
      readBarcode: (f) async => f.barcode,
      hasObject: (f) async {
        objectChecks++;
        return f.object;
      },
      clock: () => now,
      objectEveryNthFrame: nth,
    );
  }

  final int nth;
  DateTime now = DateTime(2026);
  int objectChecks = 0;
  late final ScanFramePipeline<_Frame> pipeline;

  Future<FrameOutcome> feed(_Frame frame) async {
    now = now.add(const Duration(milliseconds: 125));
    return pipeline.process(frame);
  }

  Future<List<FrameOutcome>> feedAll(int count, _Frame frame) async => [
    for (var i = 0; i < count; i++) await feed(frame),
  ];
}

void main() {
  test('barcode-only mode never needs an object callback', () async {
    var now = DateTime(2026);
    final pipeline = ScanFramePipeline<_Frame>(
      readBarcode: (f) async => f.barcode,
      clock: () => now,
      objectEveryNthFrame: 1,
    );
    for (var i = 0; i < 40; i++) {
      now = now.add(const Duration(milliseconds: 125));
      expect(await pipeline.process(_object), isA<NothingNew>());
    }
    expect(await pipeline.process(_barcode), isA<BarcodeFound>());
  });

  test('a barcode is reported and object detection is not run', () async {
    final rig = _Rig();
    final outcome = await rig.feed(_barcode);
    expect(outcome, isA<BarcodeFound>());
    expect((outcome as BarcodeFound).value, '8901');
    expect(rig.objectChecks, 0);
  });

  test('an empty scene never triggers', () async {
    final rig = _Rig();
    final outcomes = await rig.feedAll(60, _none);
    expect(outcomes.whereType<ObjectSteady>(), isEmpty);
  });

  test('an object steady for 1 s triggers exactly once', () async {
    final rig = _Rig();
    final outcomes = await rig.feedAll(40, _object); // 5 s
    expect(outcomes.whereType<ObjectSteady>(), hasLength(1));
    final index = outcomes.indexWhere((o) => o is ObjectSteady);
    expect(index, inInclusiveRange(7, 9)); // about 1 s of 125 ms frames
  });

  test('an object seen only briefly does not trigger', () async {
    final rig = _Rig();
    final outcomes = [
      ...await rig.feedAll(6, _object), // 0.75 s
      ...await rig.feedAll(20, _none),
      ...await rig.feedAll(6, _object),
    ];
    expect(outcomes.whereType<ObjectSteady>(), isEmpty);
  });

  test(
    'a flicker shorter than the loss window keeps the object steady',
    () async {
      final rig = _Rig();
      final outcomes = [
        ...await rig.feedAll(8, _object),
        ...await rig.feedAll(3, _none), // 375 ms gap
        ...await rig.feedAll(8, _object),
      ];
      expect(outcomes.whereType<ObjectSteady>(), hasLength(1));
    },
  );

  test('it fires again only after the object has left the view', () async {
    final rig = _Rig();
    final outcomes = [
      ...await rig.feedAll(20, _object),
      ...await rig.feedAll(20, _none), // 2.5 s away
      ...await rig.feedAll(20, _object),
    ];
    expect(outcomes.whereType<ObjectSteady>(), hasLength(2));
  });

  test('a barcode in view suppresses object detection for a second', () async {
    final rig = _Rig();
    await rig.feed(_barcode);
    final before = rig.objectChecks;
    final outcomes = await rig.feedAll(7, _object); // < 1 s later
    expect(rig.objectChecks, before);
    expect(outcomes.whereType<ObjectSteady>(), isEmpty);
  });

  test(
    'an object that was building up is dropped when a barcode appears',
    () async {
      final rig = _Rig();
      await rig.feedAll(8, _object); // 1 s of object
      await rig.feed(_barcode);
      final outcomes = await rig.feedAll(20, _object);
      final index = outcomes.indexWhere((o) => o is ObjectSteady);
      // must start the 1 s over after the 1 s quiet period, not fire at once
      expect(index, greaterThanOrEqualTo(15));
    },
  );

  test('object detection runs only on every third frame', () async {
    final rig = _Rig(nth: 3);
    await rig.feedAll(30, _none);
    expect(rig.objectChecks, 10);
  });
}
