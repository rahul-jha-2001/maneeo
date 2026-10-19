import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/scanner/application/image_stream_switch.dart';

class _Rig {
  _Rig({this.delay = Duration.zero}) {
    stream = ImageStreamSwitch(
      start: () async {
        log.add('start');
        await Future<void>.delayed(delay);
        if (failStarts > 0) {
          failStarts--;
          throw StateError('start failed');
        }
      },
      stop: () async {
        log.add('stop');
        await Future<void>.delayed(delay);
        if (failStops > 0) {
          failStops--;
          throw StateError('stop failed');
        }
      },
      onError: (e, _) => errors.add(e),
    );
  }

  final Duration delay;
  final log = <String>[];
  final errors = <Object>[];
  int failStarts = 0;
  int failStops = 0;
  late final ImageStreamSwitch stream;
}

void main() {
  test('enable then disable stops once', () async {
    final rig = _Rig();
    await rig.stream.request(on: true);
    await rig.stream.request(on: false);
    expect(rig.log, ['start', 'stop']);
    expect(rig.stream.running, isFalse);
  });

  test('disable then enable restarts once', () async {
    final rig = _Rig();
    await rig.stream.request(on: true);
    await rig.stream.request(on: false);
    await rig.stream.request(on: true);
    expect(rig.log, ['start', 'stop', 'start']);
    expect(rig.stream.running, isTrue);
  });

  test('duplicate requests are no-ops', () async {
    final rig = _Rig();
    await rig.stream.request(on: false);
    expect(rig.log, isEmpty);
    await rig.stream.request(on: true);
    await rig.stream.request(on: true);
    await Future.wait([
      rig.stream.request(on: true),
      rig.stream.request(on: true),
    ]);
    expect(rig.log, ['start']);
  });

  test('rapid flip-flops end in the last requested state', () async {
    final rig = _Rig(delay: const Duration(milliseconds: 5));
    final done = [
      rig.stream.request(on: true),
      rig.stream.request(on: false),
      rig.stream.request(on: true),
      rig.stream.request(on: false),
      rig.stream.request(on: true),
    ];
    await Future.wait(done);
    expect(rig.stream.running, isTrue);
    // never two starts or two stops in a row
    for (var i = 1; i < rig.log.length; i++) {
      expect(rig.log[i], isNot(rig.log[i - 1]));
    }
    expect(rig.log.last, 'start');
  });

  test('rapid flip-flops ending in off leave it stopped', () async {
    final rig = _Rig(delay: const Duration(milliseconds: 5));
    await rig.stream.request(on: true);
    final done = [
      rig.stream.request(on: false),
      rig.stream.request(on: true),
      rig.stream.request(on: false),
    ];
    await Future.wait(done);
    expect(rig.stream.running, isFalse);
    expect(rig.log.last, 'stop');
  });

  test(
    'a failing start is reported and a second enable retries the start',
    () async {
      final rig = _Rig()..failStarts = 1;
      await rig.stream.request(on: true);
      expect(rig.errors, hasLength(1));
      expect(rig.stream.running, isFalse);
      expect(rig.log, ['start']);

      await rig.stream.request(on: true);
      expect(rig.stream.running, isTrue);
      expect(rig.log, ['start', 'start']);
    },
  );

  test('a failed stop leaves running false so a later enable starts', () async {
    final rig = _Rig()..failStops = 1;
    await rig.stream.request(on: true);
    await rig.stream.request(on: false);

    expect(rig.errors, hasLength(1));
    expect(rig.stream.running, isFalse);

    await rig.stream.request(on: true);
    expect(rig.stream.running, isTrue);
    expect(rig.log, ['start', 'stop', 'start']);
  });

  test('a failing stop is retried by another disable', () async {
    final rig = _Rig()..failStops = 1;
    await rig.stream.request(on: true);
    await rig.stream.request(on: false);
    expect(rig.errors, hasLength(1));
    expect(rig.stream.running, isFalse);

    await rig.stream.request(on: false);
    expect(rig.stream.running, isFalse);
    expect(rig.log, ['start', 'stop', 'stop']);
  });

  test('disposal prevents further starts', () async {
    final rig = _Rig();
    rig.stream.dispose();
    await rig.stream.request(on: true);
    expect(rig.log, isEmpty);
  });

  test('disposal during a start stops the queued restart', () async {
    final rig = _Rig(delay: const Duration(milliseconds: 5));
    final first = rig.stream.request(on: true);
    final second = rig.stream.request(on: false);
    final third = rig.stream.request(on: true);
    rig.stream.dispose();
    await Future.wait([first, second, third]);
    expect(rig.log, ['start']);
  });

  test(
    'startFailed reports a failed start when the stream is wanted',
    () async {
      final rig = _Rig()..failStarts = 1;
      await rig.stream.request(on: true);
      expect(rig.stream.startFailed, isTrue);
    },
  );

  test('startFailed is false when the stream is intentionally off', () async {
    final rig = _Rig()..failStarts = 1;
    await rig.stream.request(on: false);
    expect(rig.stream.startFailed, isFalse);
    expect(rig.log, isEmpty);
  });

  test('startFailed clears after a successful retry', () async {
    final rig = _Rig()..failStarts = 1;
    await rig.stream.request(on: true);
    await rig.stream.request(on: true);
    expect(rig.stream.startFailed, isFalse);
    expect(rig.stream.running, isTrue);
  });

  test('startFailed is false after disposal', () async {
    final rig = _Rig()..failStarts = 1;
    await rig.stream.request(on: true);
    rig.stream.dispose();
    expect(rig.stream.startFailed, isFalse);
  });
}
