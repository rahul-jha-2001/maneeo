import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maneeo/core/config/app_config.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/features/push/push_token_registrar.dart';

class FakeSource implements PushTokenSource {
  FakeSource(this.current);
  String? current;
  int permissionAsks = 0;
  final refresh = StreamController<String>.broadcast();

  @override
  Future<String?> token() async => current;
  @override
  Stream<String> get onTokenRefresh => refresh.stream;
  @override
  Future<bool> requestPermission() async {
    permissionAsks++;
    return true;
  }
}

void main() {
  late List<http.Request> requests;
  late int status;

  PushTokenRegistrar build(FakeSource source) {
    requests = [];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response('', status);
    });
    final api = ApiClient(
      config: const AppConfig(apiBaseUrl: 'http://test-server:8000'),
      tokenProvider: ({bool forceRefresh = false}) async => 'id-token',
      storeIdProvider: () => 'store-1',
      httpClient: client,
    );
    return PushTokenRegistrar(
      apiClient: api,
      source: source,
      deviceId: () async => 'd1',
      language: () => 'hi',
    );
  }

  setUp(() => status = 204);

  test('register puts the device id and token', () async {
    final registrar = build(FakeSource('t1'));
    await registrar.register();
    expect(requests, hasLength(1));
    expect(requests.single.method, 'PUT');
    expect(requests.single.url.path, '/api/v1/devices/push-token');
    expect(jsonDecode(requests.single.body), {
      'device_id': 'd1',
      'fcm_token': 't1',
      'language': 'hi',
    });
  });

  group('pushLanguageFor', () {
    test('uses the chosen language', () {
      expect(pushLanguageFor(const Locale('hi'), const Locale('en')), 'hi');
    });
    test('follows the device language when none is chosen', () {
      expect(pushLanguageFor(null, const Locale('or', 'IN')), 'or');
    });
    test('falls back to English for a language the app does not ship', () {
      expect(pushLanguageFor(null, const Locale('ta')), 'en');
    });
  });

  test('permission is asked once across registers', () async {
    final source = FakeSource('t1');
    final registrar = build(source);
    await registrar.register();
    await registrar.register();
    expect(source.permissionAsks, 1);
  });

  test('the permission answer is known before the token arrives', () async {
    final token = Completer<String?>();
    final registrar = build(_SlowTokenSource(token.future));
    var answered = false;
    unawaited(registrar.permissionAnswered.then((_) => answered = true));

    final registering = registrar.register();
    await pumpEventQueue();
    expect(answered, isTrue);
    expect(requests, isEmpty);

    token.complete('t1');
    await registering;
    expect(requests, hasLength(1));
  });

  test('a failing permission prompt still releases waiters', () async {
    final registrar = build(_FailingPermissionSource());
    await registrar.register();
    await expectLater(registrar.permissionAnswered, completes);
  });

  test('no token means no request', () async {
    final registrar = build(FakeSource(null));
    await registrar.register();
    expect(requests, isEmpty);
  });

  test('a failing register never throws', () async {
    final registrar = build(FakeSource('t1'));
    status = 500;
    await registrar.register();
  });

  test('a token refresh registers again', () async {
    final source = FakeSource('t1');
    final registrar = build(source);
    registrar.listenForRefresh();
    source.refresh.add('t2');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(requests, hasLength(1));
    expect(jsonDecode(requests.single.body)['fcm_token'], 't2');
    registrar.dispose();
  });

  test('unregister deletes and swallows errors', () async {
    final registrar = build(FakeSource('t1'));
    status = 500;
    await registrar.unregister();
    expect(requests.single.method, 'DELETE');
    expect(requests.single.url.path, '/api/v1/devices/push-token/d1');
  });
}

class _SlowTokenSource extends FakeSource {
  _SlowTokenSource(this._token) : super(null);
  final Future<String?> _token;
  @override
  Future<String?> token() => _token;
}

class _FailingPermissionSource extends FakeSource {
  _FailingPermissionSource() : super('t1');
  @override
  Future<bool> requestPermission() async => throw StateError('no Firebase');
}
