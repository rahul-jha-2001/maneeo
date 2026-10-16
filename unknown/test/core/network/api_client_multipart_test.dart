import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';

ApiClient _client(
  MockClient mock, {
  List<bool>? refreshLog,
  void Function()? onExpired,
  void Function()? onDenied,
}) => ApiClient(
  config: const AppConfig(apiBaseUrl: 'http://test'),
  tokenProvider: ({bool forceRefresh = false}) async {
    refreshLog?.add(forceRefresh);
    return forceRefresh ? 'tok2' : 'tok';
  },
  storeIdProvider: () => 'store-1',
  httpClient: mock,
  onSessionExpired: onExpired,
  onPermissionDenied: onDenied,
);

Future<dynamic> _upload(ApiClient c) => c.postMultipart(
  '/api/v1/products/p1/images',
  fieldName: 'file',
  bytes: [1, 2, 3],
  filename: 'p.jpg',
);

Future<dynamic> _fetch(ApiClient c) =>
    c.getBytes('/api/v1/products/p1/images/i1');

http.Response _err(int status, [Map<String, dynamic>? body]) =>
    http.Response(jsonEncode(body ?? {}), status);

Map<String, dynamic> _conflict() => {
  'error': {'code': 'image_limit_reached', 'message': 'Too many images'},
};

void main() {
  test('postMultipart sends file part with auth and store headers', () async {
    late http.BaseRequest seen;
    final mock = MockClient((request) async {
      seen = request;
      return http.Response(jsonEncode({'id': 'img-1'}), 201);
    });
    final result = await _client(mock).postMultipart(
      '/api/v1/products/p1/images',
      fieldName: 'file',
      bytes: [1, 2, 3],
      filename: 'p.jpg',
    );
    expect(result['id'], 'img-1');
    expect(seen.headers['Authorization'], 'Bearer tok');
    expect(seen.headers['X-Store-ID'], 'store-1');
    expect(seen.headers['content-type'], startsWith('multipart/form-data'));
  });

  test('getBytes returns raw bytes', () async {
    final mock = MockClient((_) async => http.Response.bytes([9, 8, 7], 200));
    final bytes = await _client(mock).getBytes('/api/v1/products/p1/images/i1');
    expect(bytes, Uint8List.fromList([9, 8, 7]));
  });

  test(
    'postMultipart body has file part with name, filename, type, bytes',
    () async {
      late http.Request seen;
      final mock = MockClient((request) async {
        seen = request;
        return http.Response(jsonEncode({'id': 'x'}), 201);
      });
      await _upload(_client(mock));
      expect(seen.method, 'POST');
      final body = latin1.decode(seen.bodyBytes);
      expect(body, contains('name="file"'));
      expect(body, contains('filename="p.jpg"'));
      expect(body.toLowerCase(), contains('content-type: image/jpeg'));
      final marker = latin1.decode([13, 10, 13, 10]);
      final start = body.indexOf(marker) + 4;
      expect(seen.bodyBytes.sublist(start, start + 3), [1, 2, 3]);
    },
  );

  test('postMultipart retries once on 401 with refreshed token', () async {
    final bodies = <List<int>>[];
    final auths = <String?>[];
    var n = 0;
    final mock = MockClient((request) async {
      bodies.add(request.bodyBytes);
      auths.add(request.headers['Authorization']);
      return n++ == 0
          ? _err(401)
          : http.Response(jsonEncode({'id': 'ok'}), 201);
    });
    final log = <bool>[];
    final result = await _upload(_client(mock, refreshLog: log));
    expect(result['id'], 'ok');
    expect(log, [false, true]);
    expect(auths, ['Bearer tok', 'Bearer tok2']);
    expect(bodies[1], hasLength(bodies[0].length));
    expect(latin1.decode(bodies[1]), contains('filename="p.jpg"'));
  });

  test('postMultipart double 401 throws and expires session once', () async {
    var expired = 0;
    final mock = MockClient((_) async => _err(401));
    await expectLater(
      _upload(_client(mock, onExpired: () => expired++)),
      throwsA(isA<AuthRequiredException>()),
    );
    expect(expired, 1);
  });

  test('getBytes sends auth headers and retries once on 401', () async {
    final seen = <http.BaseRequest>[];
    final mock = MockClient((request) async {
      seen.add(request);
      return seen.length == 1 ? _err(401) : http.Response.bytes([5, 6], 200);
    });
    final log = <bool>[];
    final bytes = await _fetch(_client(mock, refreshLog: log));
    expect(bytes, Uint8List.fromList([5, 6]));
    expect(log, [false, true]);
    expect(seen[0].headers['Authorization'], 'Bearer tok');
    expect(seen[0].headers['X-Store-ID'], 'store-1');
    expect(seen[1].headers['Authorization'], 'Bearer tok2');
    expect(seen[1].headers['X-Store-ID'], 'store-1');
  });

  test('getBytes double 401 throws and expires session once', () async {
    var expired = 0;
    final mock = MockClient((_) async => _err(401));
    await expectLater(
      _fetch(_client(mock, onExpired: () => expired++)),
      throwsA(isA<AuthRequiredException>()),
    );
    expect(expired, 1);
  });

  for (final entry in <String, Future<dynamic> Function(ApiClient)>{
    'postMultipart': _upload,
    'getBytes': _fetch,
  }.entries) {
    group('${entry.key} error mapping', () {
      test('403 -> PermissionDeniedException and callback', () async {
        var denied = 0;
        final mock = MockClient((_) async => _err(403));
        await expectLater(
          entry.value(_client(mock, onDenied: () => denied++)),
          throwsA(isA<PermissionDeniedException>()),
        );
        expect(denied, 1);
      });

      test('409 unknown code -> ConflictException', () async {
        final mock = MockClient((_) async => _err(409, _conflict()));
        await expectLater(
          entry.value(_client(mock)),
          throwsA(
            isA<ConflictException>().having(
              (e) => e.message,
              'message',
              'Too many images',
            ),
          ),
        );
      });

      test('SocketException -> NetworkUnavailableException', () async {
        final mock = MockClient((_) async => throw const SocketException('x'));
        await expectLater(
          entry.value(_client(mock)),
          throwsA(isA<NetworkUnavailableException>()),
        );
      });
    });
  }
}
