import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/data/auth_gateway.dart';
import 'package:maneeo/features/auth/presentation/phone_sign_in_page.dart';

class _OtpAuthGateway implements AuthGateway {
  String? submittedVerificationId;
  String? submittedCode;
  String? requestedPhoneNumber;
  var otpSubmissions = 0;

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
    otpSubmissions += 1;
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
    requestedPhoneNumber = phoneNumber;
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

    await tester.enterText(
      find.byKey(const ValueKey('phone-number-field')),
      '9977636633',
    );
    await tester.tap(find.text('Send code'));
    await tester.pump();

    for (var index = 0; index < 6; index++) {
      expect(find.byKey(ValueKey('otp-digit-$index')), findsOneWidget);
    }

    await tester.enterText(
      find.byKey(const ValueKey('otp-code-field')),
      '123456',
    );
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

    await tester.enterText(
      find.byKey(const ValueKey('phone-number-field')),
      '9977636633',
    );
    await tester.tap(find.text('Send code'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('otp-code-field')),
      '12345',
    );
    await tester.tap(find.text('Verify and continue'));
    await tester.pump();

    expect(find.text('Please enter the 6-digit SMS code.'), findsOneWidget);
    expect(gateway.submittedCode, isNull);
  });

  testWidgets('phone input validates ten digits before calling Firebase', (
    tester,
  ) async {
    final gateway = _OtpAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gateway)],
        child: const MaterialApp(home: PhoneSignInPage()),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('phone-number-field')),
      '12345',
    );
    await tester.tap(find.text('Send code'));
    await tester.pump();

    expect(find.text('Enter a valid 10-digit mobile number.'), findsOneWidget);
    expect(gateway.requestedPhoneNumber, isNull);
  });

  testWidgets('valid phone is sent to Firebase in E.164 form', (tester) async {
    final gateway = _OtpAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gateway)],
        child: const MaterialApp(home: PhoneSignInPage()),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('phone-number-field')),
      '9977636633',
    );
    await tester.tap(find.text('Send code'));
    await tester.pump();

    expect(gateway.requestedPhoneNumber, '+919977636633');
    expect(find.text('Enter the 6-digit code'), findsOneWidget);
  });

  testWidgets('six OTP digits auto-submit exactly once', (tester) async {
    final gateway = _OtpAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gateway)],
        child: const MaterialApp(home: PhoneSignInPage()),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('phone-number-field')),
      '9977636633',
    );
    await tester.tap(find.text('Send code'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('otp-code-field')),
      '123456',
    );
    await tester.pump();

    expect(gateway.submittedCode, '123456');
    expect(gateway.otpSubmissions, 1);
  });

  testWidgets('an overlong phone number is capped at ten digits', (
    tester,
  ) async {
    final gateway = _OtpAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gateway)],
        child: const MaterialApp(home: PhoneSignInPage()),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('phone-number-field')),
      '997763663312',
    );
    await tester.tap(find.text('Send code'));
    await tester.pump();

    expect(gateway.requestedPhoneNumber, '+919977636633');
    expect(find.text('Enter a valid 10-digit mobile number.'), findsNothing);
  });

  testWidgets('separators in a pasted number are stripped', (tester) async {
    final gateway = _OtpAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gateway)],
        child: const MaterialApp(home: PhoneSignInPage()),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('phone-number-field')),
      '98765-43210',
    );
    await tester.tap(find.text('Send code'));
    await tester.pump();

    expect(gateway.requestedPhoneNumber, '+919876543210');
  });

  testWidgets('the SMS code field caps at six digits and submits once', (
    tester,
  ) async {
    final gateway = _OtpAuthGateway();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(gateway)],
        child: const MaterialApp(home: PhoneSignInPage()),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('phone-number-field')),
      '9977636633',
    );
    await tester.tap(find.text('Send code'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('otp-code-field')),
      '12345678',
    );
    await tester.pump();

    expect(gateway.submittedCode, '123456');
    expect(gateway.otpSubmissions, 1);
  });

  testWidgets('phone state fits 360x640 at 200 percent text', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(_OtpAuthGateway())],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const PhoneSignInPage(),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Send code'), findsOneWidget);
  });
}
