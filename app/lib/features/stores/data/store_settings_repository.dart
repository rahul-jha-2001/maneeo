import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

final storeSettingsRepositoryProvider = Provider(
  (ref) => StoreSettingsRepository(ref.watch(apiClientProvider)),
);
final whatsappLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

class WhatsAppStatus {
  WhatsAppStatus(Map<String, dynamic> data)
    : status = data['status'] as String,
      id = data['connection_id'] as String?,
      number = data['display_phone_number'] as String?,
      name = data['verified_name'] as String?,
      next = data['next_action'] as String?,
      verified = data['first_reply_verified_at'] != null;
  final String status;
  final String? id, number, name, next;
  final bool verified;
}

class StoreSettingsRepository {
  StoreSettingsRepository(this._api);
  final ApiClient _api;
  static const _path = '/api/v1/stores/current/whatsapp';

  Future<WhatsAppStatus> status() async =>
      WhatsAppStatus(await _api.get(_path) as Map<String, dynamic>);

  Future<Uri> start() async {
    final data = await _api.post(
      '$_path/signup-sessions',
      body: {},
      idempotencyKey: const Uuid().v4(),
    );
    final uri = Uri.tryParse(data['launch_url'] as String);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.origin != Uri.parse(_api.config.apiBaseUrl).origin ||
        uri.path != '/whatsapp/onboarding') {
      throw const FormatException('Invalid WhatsApp signup link');
    }
    return uri;
  }

  Future<void> retry(String id) async {
    await _api.post(
      '$_path/connections/$id/retry',
      body: {},
      idempotencyKey: const Uuid().v4(),
    );
  }

  Future<void> disconnect(String id) async {
    await _api.delete(
      '$_path/connections/$id',
      idempotencyKey: const Uuid().v4(),
    );
  }
}
