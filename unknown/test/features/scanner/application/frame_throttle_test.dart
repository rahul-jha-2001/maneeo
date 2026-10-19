import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_scanner_configuration.dart';
import 'package:unknown/features/scanner/application/frame_throttle.dart';
import 'package:unknown/features/scanner/application/scanner_formats.dart';

void main() {
  final t0 = DateTime(2026);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
  FrameThrottle make() =>
      FrameThrottle(interval: const Duration(milliseconds: 100));

  test('the first frame is analysed', () {
    expect(FrameThrottle().shouldProcess(t0), isTrue);
  });

  test('a frame inside the interval is dropped', () {
    final throttle = make();
    expect(throttle.shouldProcess(at(0)), isTrue);
    expect(throttle.shouldProcess(at(33)), isFalse);
    expect(throttle.shouldProcess(at(99)), isFalse);
  });

  test('a frame after the interval is analysed, measured from the last', () {
    final throttle = make();
    expect(throttle.shouldProcess(at(0)), isTrue);
    expect(throttle.shouldProcess(at(100)), isTrue);
    expect(throttle.shouldProcess(at(150)), isFalse);
    expect(throttle.shouldProcess(at(200)), isTrue);
  });

  test('a dropped frame does not push the window forward', () {
    final throttle = make();
    throttle.shouldProcess(at(0));
    for (var ms = 10; ms < 100; ms += 10) {
      expect(throttle.shouldProcess(at(ms)), isFalse);
    }
    expect(throttle.shouldProcess(at(100)), isTrue);
  });

  test('a clock going backwards does not wedge it', () {
    final throttle = make();
    expect(throttle.shouldProcess(at(10000)), isTrue);
    expect(throttle.shouldProcess(at(5000)), isTrue);
    expect(throttle.shouldProcess(at(5050)), isFalse);
    expect(throttle.shouldProcess(at(5100)), isTrue);
  });

  test('the default is about 9 frames per second', () {
    expect(FrameThrottle.defaultInterval, const Duration(milliseconds: 110));
  });

  test('single-camera formats match the mobile_scanner billing formats', () {
    String norm(String name) => name.toLowerCase().replaceAll('14', '');
    expect(
      singleCameraBarcodeFormats.map((f) => norm(f.name)).toSet(),
      billingScannerFormats.map((f) => norm(f.name)).toSet(),
    );
    expect(
      singleCameraBarcodeFormats.map((f) => f.name),
      isNot(contains('all')),
    );
  });
}
