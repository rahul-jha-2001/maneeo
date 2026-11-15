import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:maneeo/core/network/api_client.dart';

/// Where the device's push token comes from. Keeps Firebase out of tests.
abstract interface class PushTokenSource {
  Future<String?> token();
  Stream<String> get onTokenRefresh;
  Future<bool> requestPermission();
}

class FirebasePushTokenSource implements PushTokenSource {
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  @override
  Future<String?> token() => _messaging.getToken();

  @override
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }
}

/// Tells the backend which token reaches this device. Failures are logged and
/// never block the caller; registration is retried at the next app start.
class PushTokenRegistrar {
  PushTokenRegistrar({
    required ApiClient apiClient,
    required this.source,
    required this.deviceId,
  }) : _api = apiClient;

  static const _path = '/api/v1/devices/push-token';

  final ApiClient _api;
  final PushTokenSource source;
  final Future<String> Function() deviceId;
  StreamSubscription<String>? _refreshSubscription;
  bool _permissionAsked = false;

  /// Asks for permission (once), reads the token and PUTs it.
  Future<void> register() async {
    try {
      if (!_permissionAsked) {
        _permissionAsked = true;
        await source.requestPermission();
      }
      final token = await source.token();
      if (token == null || token.isEmpty) return;
      await _put(token);
    } catch (error) {
      debugPrint('Push registration failed: $error');
    }
  }

  /// Removes this device's token; call before signing out.
  Future<void> unregister() async {
    try {
      final id = await deviceId();
      await _api.delete('$_path/$id', includeStoreContext: false);
    } catch (error) {
      debugPrint('Push unregistration failed: $error');
    }
  }

  /// PUTs again on every token refresh.
  void listenForRefresh() {
    _refreshSubscription?.cancel();
    _refreshSubscription = source.onTokenRefresh.listen((token) async {
      try {
        await _put(token);
      } catch (error) {
        debugPrint('Push token refresh failed: $error');
      }
    });
  }

  void dispose() {
    _refreshSubscription?.cancel();
    _refreshSubscription = null;
  }

  Future<void> _put(String token) async {
    await _api.put(
      _path,
      body: {'device_id': await deviceId(), 'fcm_token': token},
    );
  }
}
