import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/data/payment_profile_repository.dart';
import 'package:maneeo/features/billing/domain/payment_profile.dart';
import 'package:maneeo/features/scanner/data/camera_disclosure_preferences.dart';
import 'package:maneeo/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:maneeo/features/scanner/presentation/camera_disclosure_gate.dart';
import 'package:maneeo/features/stores/data/store_settings_repository.dart';
import 'package:maneeo/features/stores/presentation/store_detail_page.dart';

class _MemoryCameraDisclosurePreferences
    implements CameraDisclosurePreferences {
  _MemoryCameraDisclosurePreferences({this.acknowledged = false});

  bool acknowledged;

  @override
  Future<bool> hasAcknowledgedCameraDisclosure() async => acknowledged;

  @override
  Future<void> markCameraDisclosureAcknowledged() async {
    acknowledged = true;
  }
}

class FakePaymentProfileRepo implements PaymentProfileRepository {
  StorePaymentProfile currentProfile = const StorePaymentProfile(
    version: 1,
    upiVpa: 'shop@upi',
    upiPayeeName: 'Test Kirana Store',
  );

  @override
  Future<StorePaymentProfile> getProfile() async => currentProfile;

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async {
    currentProfile = StorePaymentProfile(
      version: currentProfile.version + 1,
      upiVpa: upiVpa,
      upiPayeeName: upiPayeeName,
    );
    return currentProfile;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeStoreSettingsRepo implements StoreSettingsRepository {
  final List<String> events = [];
  final List<(StockPolicy, String)> calls = [];
  Exception? errorToThrow;

  @override
  Future<void> updateStockPolicy({
    required StockPolicy stockPolicy,
    required String idempotencyKey,
  }) async {
    events.add('update:${stockPolicy.apiValue}');
    calls.add((stockPolicy, idempotencyKey));
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
  }
}

class FakeSessionController extends SessionController {
  FakeSessionController(this._events, {StoreMembershipSummary? store})
    : _selectedStore = store ?? _store();

  final List<String> _events;
  final StoreMembershipSummary _selectedStore;
  int bootstrapCalls = 0;

  @override
  SessionState build() => SessionReady(
    user: UserProfile(
      id: 'user-1',
      firebaseUid: 'uid-1',
      phoneNumber: '+919999999999',
      displayName: 'Owner',
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
    selectedStore: _selectedStore,
    allStores: [_selectedStore],
  );

  @override
  Future<void> bootstrap() async {
    bootstrapCalls++;
    _events.add('bootstrap');
  }
}

StoreMembershipSummary _store({
  bool isOwner = true,
  StockPolicy stockPolicy = StockPolicy.warn,
}) => StoreMembershipSummary(
  storeId: 'store-1',
  storeName: 'Test Store',
  isOwner: isOwner,
  roles: isOwner ? {'owner'} : {'cashier'},
  permissions: {},
  membershipStatus: 'active',
  membershipVersion: 1,
  createdAt: DateTime(2026),
  stockPolicy: stockPolicy,
);

Future<void> pumpPage(
  WidgetTester tester, {
  FakePaymentProfileRepo? repo,
  FakeStoreSettingsRepo? settingsRepo,
  FakeSessionController? sessionController,
  StoreMembershipSummary? store,
  CameraDisclosurePreferences? preferences,
}) async {
  final r = repo ?? FakePaymentProfileRepo();
  final sr = settingsRepo ?? FakeStoreSettingsRepo();
  final selectedStore = store ?? _store();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        paymentProfileRepositoryProvider.overrideWithValue(r),
        storeSettingsRepositoryProvider.overrideWithValue(sr),
        if (sessionController != null)
          sessionControllerProvider.overrideWith(() => sessionController),
        if (preferences != null)
          cameraDisclosurePreferencesProvider.overrideWithValue(preferences),
      ],
      child: MaterialApp(home: StoreDetailPage(selectedStore: selectedStore)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders store name and existing UPI profile', (tester) async {
    await pumpPage(tester);

    expect(find.text('Test Store'), findsOneWidget);
    expect(find.byKey(storeDetailUpiVpaKey), findsOneWidget);
    expect(find.text('shop@upi'), findsOneWidget);
    expect(find.text('Test Kirana Store'), findsOneWidget);
  });

  testWidgets('validation: VPA empty with name shows error', (tester) async {
    await pumpPage(tester);

    await tester.enterText(find.byKey(storeDetailUpiVpaKey), '');
    await tester.enterText(find.byKey(storeDetailUpiNameKey), 'Name Only');
    await tester.tap(find.byKey(storeDetailSaveUpiKey));
    await tester.pump();

    expect(find.text('UPI ID is required'), findsOneWidget);
  });

  testWidgets('validation: name empty with VPA shows error', (tester) async {
    await pumpPage(tester);

    await tester.enterText(find.byKey(storeDetailUpiVpaKey), 'vpa@upi');
    await tester.enterText(find.byKey(storeDetailUpiNameKey), '');
    await tester.tap(find.byKey(storeDetailSaveUpiKey));
    await tester.pump();

    expect(find.text('Payee Name is required'), findsOneWidget);
  });

  testWidgets('save success shows snackbar', (tester) async {
    await pumpPage(tester);

    await tester.enterText(find.byKey(storeDetailUpiVpaKey), 'new@upi');
    await tester.enterText(find.byKey(storeDetailUpiNameKey), 'New Store');
    await tester.tap(find.byKey(storeDetailSaveUpiKey));
    await tester.pumpAndSettle();

    expect(find.text('UPI settings saved'), findsOneWidget);
  });

  testWidgets(
    'unacknowledged payment QR scan shows the disclosure and does not build the scanner',
    (tester) async {
      final preferences = _MemoryCameraDisclosurePreferences();
      await pumpPage(tester, preferences: preferences);

      await tester.tap(find.byKey(storeDetailScanQrKey));
      await tester.pumpAndSettle();

      expect(find.text(cameraDisclosureCopy), findsOneWidget);
      // The widget that starts the camera must not exist yet, so the system
      // permission prompt cannot have been triggered.
      expect(find.byType(BarcodeScannerView), findsNothing);
    },
  );

  testWidgets('acknowledged payment QR scan builds the scanner immediately', (
    tester,
  ) async {
    final preferences = _MemoryCameraDisclosurePreferences(acknowledged: true);
    await pumpPage(tester, preferences: preferences);

    await tester.tap(find.byKey(storeDetailScanQrKey));
    await tester.pumpAndSettle();

    expect(find.byType(BarcodeScannerView), findsOneWidget);
    expect(find.text(cameraDisclosureCopy), findsNothing);
  });

  testWidgets('owner sees stock policy control with all three options', (
    tester,
  ) async {
    await pumpPage(tester, store: _store(isOwner: true));

    expect(find.text('When recorded stock runs out'), findsOneWidget);
    expect(find.text('Sell without asking'), findsOneWidget);
    expect(find.text('Warn the cashier'), findsOneWidget);
    expect(find.text("Don't allow the sale"), findsOneWidget);
  });

  testWidgets('non-owner does not see stock policy control', (tester) async {
    await pumpPage(tester, store: _store(isOwner: false));

    expect(find.text('When recorded stock runs out'), findsNothing);
    expect(find.text('Sell without asking'), findsNothing);
    expect(find.text('Warn the cashier'), findsNothing);
    expect(find.text("Don't allow the sale"), findsNothing);
  });

  testWidgets('saving stock policy calls PUT API then session bootstrap', (
    tester,
  ) async {
    final settingsRepo = FakeStoreSettingsRepo();
    final sessionController = FakeSessionController(settingsRepo.events);

    await pumpPage(
      tester,
      settingsRepo: settingsRepo,
      sessionController: sessionController,
      store: _store(isOwner: true, stockPolicy: StockPolicy.warn),
    );

    await tester.ensureVisible(find.text("Don't allow the sale"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't allow the sale"));
    await tester.pumpAndSettle();

    expect(settingsRepo.calls, hasLength(1));
    expect(settingsRepo.calls.single.$1, StockPolicy.block);
    expect(settingsRepo.calls.single.$2, isNotEmpty);
    expect(sessionController.bootstrapCalls, 1);
    expect(settingsRepo.events, ['update:block', 'bootstrap']);
  });

  testWidgets(
    'failure saving stock policy shows error snackbar and skips bootstrap',
    (tester) async {
      final settingsRepo = FakeStoreSettingsRepo()
        ..errorToThrow = const PermissionDeniedException('Owner only');
      final sessionController = FakeSessionController(settingsRepo.events);

      await pumpPage(
        tester,
        settingsRepo: settingsRepo,
        sessionController: sessionController,
        store: _store(isOwner: true, stockPolicy: StockPolicy.warn),
      );

      await tester.ensureVisible(find.text('Sell without asking'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sell without asking'));
      await tester.pumpAndSettle();

      expect(sessionController.bootstrapCalls, 0);
      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, AppColors.error);
      expect(
        tester
            .widget<RadioGroup<StockPolicy>>(
              find.byType(RadioGroup<StockPolicy>),
            )
            .groupValue,
        StockPolicy.warn,
      );
    },
  );

  testWidgets('tapping already-selected stock policy is a no-op', (
    tester,
  ) async {
    final settingsRepo = FakeStoreSettingsRepo();
    final sessionController = FakeSessionController(settingsRepo.events);

    await pumpPage(
      tester,
      settingsRepo: settingsRepo,
      sessionController: sessionController,
      store: _store(isOwner: true, stockPolicy: StockPolicy.warn),
    );

    await tester.ensureVisible(find.text('Warn the cashier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Warn the cashier'));
    await tester.pumpAndSettle();

    expect(settingsRepo.calls, isEmpty);
    expect(sessionController.bootstrapCalls, 0);
  });

  testWidgets('retrying failed stock policy save reuses idempotency key', (
    tester,
  ) async {
    final settingsRepo = FakeStoreSettingsRepo()
      ..errorToThrow = const NetworkUnavailableException();
    final sessionController = FakeSessionController(settingsRepo.events);

    await pumpPage(
      tester,
      settingsRepo: settingsRepo,
      sessionController: sessionController,
      store: _store(isOwner: true, stockPolicy: StockPolicy.warn),
    );

    await tester.ensureVisible(find.text("Don't allow the sale"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't allow the sale"));
    await tester.pumpAndSettle();

    settingsRepo.errorToThrow = null;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't allow the sale"));
    await tester.pumpAndSettle();

    expect(settingsRepo.calls, hasLength(2));
    expect(settingsRepo.calls[0].$2, settingsRepo.calls[1].$2);
    expect(sessionController.bootstrapCalls, 1);
  });
}
