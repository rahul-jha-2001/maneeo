import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maneeo/core/config/app_config.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/stores/data/store_settings_repository.dart';

void main() {
  test('updateStockPolicy PUTs stock_policy with Idempotency-Key and store context', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(
        jsonEncode({
          'id': 'store-1',
          'name': 'Test Store',
          'currency_code': 'INR',
          'store_type': 'kirana_grocery',
          'stock_policy': 'block',
          'created_at': '2026-10-15T10:00:00.000Z',
        }),
        200,
      );
    });

    final apiClient = ApiClient(
      config: const AppConfig(apiBaseUrl: 'https://example.test'),
      tokenProvider: ({bool forceRefresh = false}) async => 'tok-123',
      storeIdProvider: () => 'store-1',
      httpClient: client,
    );

    final repo = RemoteStoreSettingsRepository(apiClient: apiClient);
    await repo.updateStockPolicy(
      stockPolicy: StockPolicy.block,
      idempotencyKey: 'idem-abc',
    );

    expect(captured.method, 'PUT');
    expect(captured.url.path, '/api/v1/stores/current/stock-policy');
    expect(captured.headers['Idempotency-Key'], 'idem-abc');
    expect(captured.headers['X-Store-ID'], 'store-1');
    expect(captured.headers['Authorization'], 'Bearer tok-123');
    expect(jsonDecode(captured.body), {'stock_policy': 'block'});
  });
}
