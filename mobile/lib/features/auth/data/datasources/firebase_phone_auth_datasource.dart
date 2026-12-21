import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../../core/error/app_exception.dart';

/// Wraps Firebase Phone Auth: the SDK sends and verifies the SMS code entirely
/// client-side. The resulting ID token is handed to [AuthRemoteDataSource.firebaseLogin]
/// so the backend can verify it and issue Garuda's own tokens.
class FirebasePhoneAuthDataSource {
  FirebasePhoneAuthDataSource(this._auth);

  final FirebaseAuth _auth;

  /// The pending web sign-in from [_sendCodeWeb]; null on Android/iOS.
  ConfirmationResult? _webConfirmation;

  /// Starts phone verification. Resolves with a verification ID once Firebase has sent
  /// the SMS. On some Android devices Firebase can auto-verify without user input, in
  /// which case [onAutoVerified] fires with the signed-in user's ID token instead.
  Future<String> sendCode({
    required String phoneNumber,
    required void Function(String idToken) onAutoVerified,
  }) {
    if (kIsWeb) return _sendCodeWeb(phoneNumber);
    final completer = Completer<String>();
    _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (credential) async {
        try {
          onAutoVerified(await _signIn(credential));
        } on FirebaseAuthException catch (e) {
          if (!completer.isCompleted) completer.completeError(_mapError(e));
          return;
        }
        // Auto-verified: the caller already has its result via onAutoVerified and never
        // needs a verification ID. Complete with '' so a pending await doesn't hang.
        if (!completer.isCompleted) completer.complete('');
      },
      verificationFailed: (e) {
        if (!completer.isCompleted) completer.completeError(_mapError(e));
      },
      codeSent: (verificationId, _) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      codeAutoRetrievalTimeout: (verificationId) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
    );
    return completer.future;
  }

  /// Web has no `verifyPhoneNumber`: `signInWithPhoneNumber` runs Firebase's invisible
  /// reCAPTCHA and returns a [ConfirmationResult]. Kept until [confirmCode] so the code is
  /// confirmed through it; there is no auto-verification on web.
  Future<String> _sendCodeWeb(String phoneNumber) async {
    try {
      final result = await _auth.signInWithPhoneNumber(phoneNumber);
      _webConfirmation = result;
      return result.verificationId;
    } on FirebaseAuthException catch (e) {
      throw _mapError(e);
    }
  }

  /// Confirms the user-entered SMS code and returns the signed-in user's Firebase ID token.
  Future<String> confirmCode({
    required String verificationId,
    required String smsCode,
  }) async {
    final web = _webConfirmation;
    if (kIsWeb && web != null && web.verificationId == verificationId) {
      try {
        final result = await web.confirm(smsCode);
        _webConfirmation = null;
        return (await result.user!.getIdToken())!;
      } on FirebaseAuthException catch (e) {
        throw _mapError(e);
      }
    }
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode,
    );
    try {
      return await _signIn(credential);
    } on FirebaseAuthException catch (e) {
      throw _mapError(e);
    }
  }

  Future<String> _signIn(PhoneAuthCredential credential) async {
    final result = await _auth.signInWithCredential(credential);
    final idToken = await result.user!.getIdToken();
    return idToken!;
  }

  AppException _mapError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-phone-number':
        return const ValidationException(
          'Enter a valid mobile number.',
          fieldErrors: {
            'phone_number': ['Invalid phone number.'],
          },
        );
      case 'invalid-verification-code':
      case 'invalid-verification-id':
      case 'session-expired':
        return const ValidationException(
          'Invalid or expired OTP. Please request a new one.',
          fieldErrors: {
            'otp': ['Invalid OTP.'],
          },
        );
      case 'too-many-requests':
        return const ValidationException(
          'Too many attempts. Please try again later.',
        );
      case 'network-request-failed':
        return const NetworkException();
      default:
        return ValidationException(
          e.message ?? 'Sign-in failed. Please try again.',
        );
    }
  }
}
