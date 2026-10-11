import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/data/auth_gateway.dart';
import 'package:unknown/features/auth/presentation/phone_sign_in_page.dart';

class _OtpAuthGateway implements AuthGateway {
  String? submittedVerificationId;
  String? submittedCode;

  @override
  Stream<String?> get authStateChanges => const Stream.empty();

  @override
  String? get currentPhoneNumber => null;

  @override
  String? get currentUid => null;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => null;

  @override
  Future<void> signInWithOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    submittedVerificationId = verificationId;
    submittedCode = smsCode;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(AppException error) onVerificationFailed,
    required void Function(String verificationId) onCodeAutoRetrievalTimeout,
  }) async {
    onCodeSent('verification-123', null);
  }
}

void main() {
  testWidgets('OTP is entered through six boxes and submitted as one code', (
    tester,
  ) async {
    final gateway = _OtpAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gateway)],
        child: const MaterialApp(home: PhoneSignInPage()),
      ),
    );

    await tester.enterText(find.byType(TextField), '9977636633');
    await tester.tap(find.text('Get OTP'));
    await tester.pump();

    for (var index = 0; index < 6; index++) {
      expect(find.byKey(ValueKey('otp-digit-$index')), findsOneWidget);
    }

    await tester.enterText(
      find.byKey(const ValueKey('otp-code-field')),
      '123456',
    );
    await tester.pump();
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();

    expect(gateway.submittedVerificationId, 'verification-123');
    expect(gateway.submittedCode, '123456');
  });

  testWidgets('an incomplete OTP is rejected before Firebase submission', (
    tester,
  ) async {
    final gateway = _OtpAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gateway)],
        child: const MaterialApp(home: PhoneSignInPage()),
      ),
    );

    await tester.enterText(find.byType(TextField), '9977636633');
    await tester.tap(find.text('Get OTP'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('otp-code-field')),
      '12345',
    );
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();

    expect(find.text('Please enter the 6-digit SMS code.'), findsOneWidget);
    expect(gateway.submittedCode, isNull);
  });
}
