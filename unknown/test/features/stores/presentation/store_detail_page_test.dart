import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/data/payment_profile_repository.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:unknown/features/stores/presentation/store_detail_page.dart';

class _FakePaymentProfileRepo implements PaymentProfileRepository {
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

StoreMembershipSummary _store() => StoreMembershipSummary(
      storeId: 'store-1',
      storeName: 'Test Store',
      isOwner: true,
      roles: {'owner'},
      permissions: {},
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: DateTime(2026),
    );

Future<void> pumpPage(
  WidgetTester tester, {
  _FakePaymentProfileRepo? repo,
}) async {
  final r = repo ?? _FakePaymentProfileRepo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        paymentProfileRepositoryProvider.overrideWithValue(r),
      ],
      child: MaterialApp(
        home: StoreDetailPage(selectedStore: _store()),
      ),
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
}
