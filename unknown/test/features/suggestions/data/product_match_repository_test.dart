import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:unknown/core/config/app_config.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/suggestions/data/product_match_repository.dart';

RemoteProductMatchRepository _repo(
  MockClient mock, {
  Duration timeout = const Duration(seconds: 8),
}) => RemoteProductMatchRepository(
  apiClient: ApiClient(
    config: const AppConfig(apiBaseUrl: 'http://test'),
    tokenProvider: ({bool forceRefresh = false}) async => 'tok',
    storeIdProvider: () => 'store-1',
    httpClient: mock,
  ),
  timeout: timeout,
);

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);

  test(
    'posts the image to /api/v1/product-matches and parses suggestions',
    () async {
      late http.BaseRequest seen;
      final mock = MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'model_id': 'm',
            'matches': [
              {
                'product_id': 'p1',
                'name': 'Loose Onion',
                'primary_image_id': 'i1',
                'score': 0.91,
              },
              {
                'product_id': 'p2',
                'name': 'Potato',
                'primary_image_id': null,
                'score': 0.62,
              },
            ],
          }),
          200,
        );
      });
      final result = await _repo(mock).match(bytes);
      expect(seen.method, 'POST');
      expect(seen.url.path, '/api/v1/product-matches');
      expect(result.map((s) => s.name), ['Loose Onion', 'Potato']);
      expect(result.first.primaryImageId, 'i1');
      expect(result.last.primaryImageId, isNull);
      expect(result.first.score, closeTo(0.91, 1e-9));
    },
  );

  test('an empty match list is an empty result', () async {
    final mock = MockClient(
      (_) async =>
          http.Response(jsonEncode({'model_id': 'm', 'matches': []}), 200),
    );
    expect(await _repo(mock).match(bytes), isEmpty);
  });

  test('403 surfaces as an AppException for the caller to swallow', () async {
    final mock = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'code': 'permission_denied', 'message': 'no'},
        }),
        403,
      ),
    );
    expect(() => _repo(mock).match(bytes), throwsA(isA<AppException>()));
  });

  test('a slow server times out instead of hanging', () async {
    final mock = MockClient((_) async {
      await Future<void>.delayed(const Duration(seconds: 2));
      return http.Response(jsonEncode({'matches': []}), 200);
    });
    expect(
      () =>
          _repo(mock, timeout: const Duration(milliseconds: 100)).match(bytes),
      throwsA(isA<Exception>()),
    );
  });
}
