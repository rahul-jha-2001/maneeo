import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maneeo/core/config/app_config.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/stores/presentation/store_detail_page.dart';
import 'package:maneeo/features/stores/data/store_settings_repository.dart';

import 'store_detail_page_test.dart' show FakePaymentProfileRepo;

void main() {
  Uri? launched;
  final reads = <String>[];
  late Map<String, dynamic> status;
  late List<String> mutations;
  setUp(() {
    status = {
      'status': 'active',
      'connection_id': 'route',
      'display_phone_number': '+91 123',
      'verified_name': 'Shop',
      'first_reply_verified_at': '2026-01-01',
    };
    mutations = [];
    reads.clear();
  });
  Future<void> showPage(WidgetTester t, {bool owner = true}) async {
    t.view.physicalSize = const Size(900, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final requests = <http.Request>[];
    addTearDown(() {
      for (final r in requests) {
        expect(r.headers["X-Store-ID"], "store");
        if (r.method != "GET") {
          expect(r.headers["Idempotency-Key"], isNotEmpty);
        }
      }
    });
    final api = ApiClient(
      config: const AppConfig(apiBaseUrl: 'https://shop.test'),
      tokenProvider: ({bool forceRefresh = false}) async => 'test',
      storeIdProvider: () => 'store',
      httpClient: MockClient((r) async {
        requests.add(r);
        if (r.method == "GET") reads.add(status["status"] as String);
        if (r.method == 'GET') return http.Response(jsonEncode(status), 200);
        mutations.add(r.url.path);
        if (r.method == 'DELETE') {
          status = {'status': 'disconnected', 'next_action': 'connect'};
          return http.Response('', 204);
        }
        return http.Response(
          jsonEncode({
            'launch_url':
                'https://shop.test/whatsapp/onboarding#session=s&handoff=h',
          }),
          201,
        );
      }),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          whatsappLauncherProvider.overrideWithValue((uri) async {
            launched = uri;
            return true;
          }),
          paymentProfileRepositoryProvider.overrideWithValue(
            FakePaymentProfileRepo(),
          ),
        ],
        child: MaterialApp(
          home: StoreDetailPage(
            selectedStore: StoreMembershipSummary(
              storeId: 'store',
              storeName: 'Store',
              isOwner: owner,
              roles: {},
              permissions: {},
              membershipStatus: 'active',
              membershipVersion: 1,
              createdAt: DateTime(2025),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('staff can verify delivery without mutation controls', (t) async {
    await showPage(t, owner: false);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('First reply delivered'), findsOneWidget);
    expect(find.text('Disconnect'), findsNothing);
  });
  testWidgets('confirm disconnect and refresh', (t) async {
    await showPage(t);
    expect(find.text('+91 123'), findsOneWidget);
    expect(find.text('Shop'), findsOneWidget);
    await t.tap(find.text('Disconnect'));
    await t.pumpAndSettle();
    expect(mutations, isEmpty);
    await t.tap(find.text('Disconnect').last);
    await t.pumpAndSettle();
    expect(mutations.single, endsWith('/connections/route'));
    expect(find.text('Connect'), findsOneWidget);
  });
  for (final entry in {
    'retry': 'Retry',
    'reauthorize': 'Reconnect',
    'add_payment_method': 'Add a payment method in Meta, then retry.',
    'open_business_app': 'Open WhatsApp Business on your phone, then retry.',
  }.entries) {
    testWidgets('owner action ${entry.key}', (t) async {
      status.addAll({'status': 'needs_attention', 'next_action': entry.key});
      await showPage(t);
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
      if (entry.key == 'retry') {
        await t.tap(find.text('Retry'));
        await t.pumpAndSettle();
        expect(mutations.single, endsWith('/connections/route/retry'));
      }
    });
  }
  testWidgets('connecting refreshes on resume', (t) async {
    status['status'] = 'connecting';
    await showPage(t);
    expect(find.text('Connecting'), findsOneWidget);
    status['status'] = 'active';
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(reads, ["connecting", "active"]);
    await t.pump();
    await t.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
  });
  testWidgets('launch browser with handoff fragment', (t) async {
    status = {'status': 'disconnected', 'next_action': 'connect'};
    await showPage(t);
    await t.tap(find.text('Connect'));
    await t.pumpAndSettle();
    expect(mutations.single, endsWith('/signup-sessions'));
    expect(launched?.fragment, 'session=s&handoff=h');
  });
}
