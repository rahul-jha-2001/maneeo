import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/inventory/data/product_image_repository.dart';

ApiClient _client(MockClient mock) => ApiClient(
  config: const AppConfig(apiBaseUrl: 'http://test'),
  tokenProvider: ({bool forceRefresh = false}) async => 'tok',
  storeIdProvider: () => 'store-1',
  httpClient: mock,
);

Map<String, dynamic> _img(String id, int position) => {
  'id': id,
  'product_id': 'p1',
  'position': position,
  'width': 100,
  'height': 100,
  'byte_size': 10,
  'content_type': 'image/jpeg',
  'created_at': '2026-10-14T00:00:00Z',
};

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  late http.BaseRequest? seen;
  late int calls;

  RemoteProductImageRepository repoFor(
    http.Response Function(http.Request r) handler,
  ) {
    seen = null;
    calls = 0;
    return RemoteProductImageRepository(
      apiClient: _client(
        MockClient((r) async {
          seen = r;
          calls++;
          return handler(r);
        }),
      ),
    );
  }

  test('list parses items ordered by position', () async {
    final repo = repoFor(
      (_) => _json({
        'items': [_img('i1', 0), _img('i2', 1)],
      }),
    );
    final items = await repo.list('p1');
    expect(items.map((e) => e.id), ['i1', 'i2']);
    expect(items.map((e) => e.position), [0, 1]);
    expect(items.first.productId, 'p1');
    expect(seen!.method, 'GET');
    expect(seen!.url.path, '/api/v1/products/p1/images');
  });

  test('upload posts multipart and returns the created info', () async {
    final repo = repoFor((_) => _json(_img('i9', 2), 201));
    final info = await repo.upload('p1', Uint8List.fromList([1, 2, 3]));
    expect(info.id, 'i9');
    expect(info.position, 2);
    expect(seen!.method, 'POST');
    expect(seen!.url.path, '/api/v1/products/p1/images');
    expect(seen!.headers['content-type'], startsWith('multipart/form-data'));
  });

  test('upload surfaces the 5-photo cap as ConflictException', () async {
    final repo = repoFor(
      (_) => _json({
        'error': {'code': 'image_limit_reached', 'message': 'Too many images'},
      }, 409),
    );
    await expectLater(
      repo.upload('p1', Uint8List.fromList([1])),
      throwsA(isA<ConflictException>()),
    );
  });

  test(
    'fetch requests size=thumb by default and size=full when asked',
    () async {
      final repo = repoFor((_) => http.Response.bytes([9, 8, 7], 200));
      final thumb = await repo.fetch('p1', 'i1');
      expect(thumb, [9, 8, 7]);
      expect(seen!.method, 'GET');
      expect(seen!.url.path, '/api/v1/products/p1/images/i1');
      expect(seen!.url.queryParameters['size'], 'thumb');

      await repo.fetch('p1', 'i1', thumbnail: false);
      expect(seen!.url.queryParameters['size'], 'full');
      expect(calls, 2);
    },
  );

  test('reorder PUTs the ordered ids', () async {
    final repo = repoFor(
      (r) => _json({
        'items': [_img('i2', 0), _img('i1', 1)],
      }),
    );
    final items = await repo.reorder('p1', ['i2', 'i1']);
    expect(items.map((e) => e.id), ['i2', 'i1']);
    final req = seen! as http.Request;
    expect(req.method, 'PUT');
    expect(req.url.path, '/api/v1/products/p1/images/order');
    expect(jsonDecode(req.body), {
      'image_ids': ['i2', 'i1'],
    });
  });

  test('delete issues DELETE and accepts 204', () async {
    final repo = repoFor((_) => http.Response('', 204));
    await repo.delete('p1', 'i1');
    expect(seen!.method, 'DELETE');
    expect(seen!.url.path, '/api/v1/products/p1/images/i1');
  });
}
