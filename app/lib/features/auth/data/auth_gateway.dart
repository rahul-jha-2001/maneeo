import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:maneeo/core/errors/app_exception.dart';

abstract interface class AuthGateway {
  Stream<String?> get authStateChanges;
  String? get currentUid;
  String? get currentPhoneNumber;
  Future<String?> getIdToken({bool forceRefresh = false});

  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(AppException error) onVerificationFailed,
    required void Function(String verificationId) onCodeAutoRetrievalTimeout,
  });

  Future<void> signInWithOtp({
    required String verificationId,
    required String smsCode,
  });

  Future<void> signOut();
}

class FirebaseAuthGateway implements AuthGateway {
  FirebaseAuthGateway({fb.FirebaseAuth? firebaseAuth})
    : _customAuth = firebaseAuth;

  final fb.FirebaseAuth? _customAuth;

  fb.FirebaseAuth get _auth => _customAuth ?? fb.FirebaseAuth.instance;

  @override
  Stream<String?> get authStateChanges =>
      _auth.authStateChanges().map((user) => user?.uid);

  @override
  String? get currentUid => _auth.currentUser?.uid;

  @override
  String? get currentPhoneNumber => _auth.currentUser?.phoneNumber;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      return await user.getIdToken(forceRefresh);
    } on fb.FirebaseAuthException catch (e) {
      // A phone without network (or asleep) cannot refresh the token. That is
      // being offline, not a broken session, so callers can fall back to the
      // cached session instead of showing an error.
      if (e.code == 'network-request-failed') {
        throw const NetworkUnavailableException();
      }
      rethrow;
    }
  }

  @override
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(AppException error) onVerificationFailed,
    required void Function(String verificationId) onCodeAutoRetrievalTimeout,
  }) async {
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (fb.PhoneAuthCredential credential) async {
          try {
            await _auth.signInWithCredential(credential);
          } catch (e) {
            onVerificationFailed(_mapFirebaseException(e));
          }
        },
        verificationFailed: (fb.FirebaseAuthException e) {
          onVerificationFailed(_mapFirebaseException(e));
        },
        codeSent: (String verificationId, int? resendToken) {
          onCodeSent(verificationId, resendToken);
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          onCodeAutoRetrievalTimeout(verificationId);
        },
        timeout: const Duration(seconds: 60),
      );
    } catch (e) {
      onVerificationFailed(_mapFirebaseException(e));
    }
  }

  @override
  Future<void> signInWithOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    try {
      final credential = fb.PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      await _auth.signInWithCredential(credential);
    } catch (e) {
      throw _mapFirebaseException(e);
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
  }

  AppException _mapFirebaseException(dynamic error) {
    if (error is fb.FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-phone-number':
          return const ValidationException('Invalid phone number format.');
        case 'invalid-verification-code':
          return const ValidationException(
            'Invalid SMS code. Please re-check.',
          );
        case 'session-expired':
          return const ValidationException(
            'SMS code expired. Please request a new code.',
          );
        case 'quota-exceeded':
        case 'too-many-requests':
          return const ValidationException(
            'SMS quota or rate limit exceeded. Please try again later.',
          );
        case 'network-request-failed':
          return const NetworkUnavailableException(
            'Network error during authentication.',
          );
        default:
          return UnexpectedServerException(
            error.message ?? 'Authentication failed',
            error.code,
          );
      }
    }
    if (error is AppException) return error;
    return UnexpectedServerException(error.toString());
  }
}
