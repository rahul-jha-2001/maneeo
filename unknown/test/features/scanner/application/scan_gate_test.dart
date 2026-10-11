import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/application/scan_gate.dart';

void main() {
  final start = DateTime.utc(2026, 10, 6, 10);

  test('accepts the first non-empty value', () {
    final gate = ScanGate();

    expect(gate.accept(' 890123 ', start), isTrue);
  });

  test('rejects the same value inside the debounce window', () {
    final gate = ScanGate(debounceWindow: const Duration(seconds: 1));

    expect(gate.accept('123', start), isTrue);
    expect(
      gate.accept('123', start.add(const Duration(milliseconds: 999))),
      isFalse,
    );
  });

  test(
    'rejects a continuously visible value as long as frames keep arriving',
    () {
      final gate = ScanGate(coolOffDuration: const Duration(seconds: 1));

      expect(gate.accept('123', start), isTrue);
      for (var i = 1; i <= 30; i++) {
        expect(
          gate.accept('123', start.add(Duration(milliseconds: i * 200))),
          isFalse,
        );
      }
    },
  );

  test('accepts the same value after it has left the frame for the cool-off duration', () {
    final gate = ScanGate(coolOffDuration: const Duration(seconds: 1));

    expect(gate.accept('123', start), isTrue);
    // Item leaves the frame: no frames arrive for 1.5 seconds
    expect(
      gate.accept('123', start.add(const Duration(milliseconds: 1500))),
      isTrue,
    );
  });

  test('accepts a different value immediately', () {
    final gate = ScanGate(debounceWindow: const Duration(seconds: 1));

    expect(gate.accept('123', start), isTrue);
    expect(
      gate.accept('456', start.add(const Duration(milliseconds: 10))),
      isTrue,
    );
  });

  test('rejects blank values without affecting the next scan', () {
    final gate = ScanGate();

    expect(gate.accept('   ', start), isFalse);
    expect(gate.accept('123', start), isTrue);
  });

  test('reset allows the same value immediately', () {
    final gate = ScanGate(debounceWindow: const Duration(seconds: 10));

    expect(gate.accept('123', start), isTrue);
    gate.reset();

    expect(gate.accept('123', start), isTrue);
  });

  test(
    'an older out-of-order detection cannot bypass duplicate protection',
    () {
      final gate = ScanGate(debounceWindow: const Duration(seconds: 1));

      expect(gate.accept('123', start), isTrue);
      expect(
        gate.accept('123', start.subtract(const Duration(milliseconds: 1))),
        isFalse,
      );
    },
  );
}
