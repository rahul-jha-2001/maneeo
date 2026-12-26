import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/l10n/locale_controller.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/push/push_messages.dart';
import 'package:maneeo/features/push/push_token_registrar.dart';

final pushTokenSourceProvider = Provider<PushTokenSource>(
  (ref) => FirebasePushTokenSource(),
);

final pushMessageSourceProvider = Provider<PushMessageSource>(
  (ref) => FirebasePushMessageSource(),
);

final pushTokenRegistrarProvider = Provider<PushTokenRegistrar>((ref) {
  final registrar = PushTokenRegistrar(
    apiClient: ref.watch(apiClientProvider),
    source: ref.watch(pushTokenSourceProvider),
    deviceId: () async =>
        (await ref.read(deviceIdentityStoreProvider).getOrCreate()).deviceId,
    language: () => pushLanguageFor(
      ref.read(localeControllerProvider),
      PlatformDispatcher.instance.locale,
    ),
  );
  ref.onDispose(registrar.dispose);
  return registrar;
});
