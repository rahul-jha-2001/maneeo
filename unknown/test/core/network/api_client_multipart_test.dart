import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/network/api_client.dart';

ApiClient _client(MockClient mock) => ApiClient(
  config: const AppConfig(apiBaseUrl: 'http://test'),
  tokenProvider: ({bool forceRefresh = false}) async => 'tok',
  storeIdProvider: () => 'store-1',
  httpClient: mock,
);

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
    final mock = MockClient(
      (_) async => http.Response.bytes([9, 8, 7], 200),
    );
    final bytes = await _client(mock).getBytes('/api/v1/products/p1/images/i1');
    expect(bytes, Uint8List.fromList([9, 8, 7]));
  });
}
