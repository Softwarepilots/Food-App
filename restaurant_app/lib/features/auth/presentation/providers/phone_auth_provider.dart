import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/error/failure.dart';
import 'auth_provider.dart';

/// The Partner's phone-OTP flow, shared by Login and Register:
/// 1. [sendCode] asks Firebase to text a code (stores the verification ID),
/// 2. the OTP screen calls [verify], which confirms the code with Firebase and swaps the
///    ID token for Garuda tokens via #66.
///
/// Registration carries the name, gender and verified email (with its password and code)
/// through to #66, which creates the owner account. On login, a number with no account comes back
/// as [PhoneAuthState.notRegistered], so the screen can offer "Register here".
class PhoneAuthState extends Equatable {
  final String phoneNumber;
  final String? verificationId;
  final String? fullName;
  final String? gender;
  final String? email;
  final String? password;
  final String? emailCode;
  final bool isSending;
  final bool isVerifying;
  final bool notRegistered;
  final Failure? failure;

  const PhoneAuthState({
    this.phoneNumber = '',
    this.verificationId,
    this.fullName,
    this.gender,
    this.email,
    this.password,
    this.emailCode,
    this.isSending = false,
    this.isVerifying = false,
    this.notRegistered = false,
    this.failure,
  });

  bool get isRegistering => (fullName ?? '').isNotEmpty;

  PhoneAuthState copyWith({
    String? phoneNumber,
    String? verificationId,
    String? fullName,
    String? gender,
    bool? isSending,
    bool? isVerifying,
    bool? notRegistered,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return PhoneAuthState(
      phoneNumber: phoneNumber ?? this.phoneNumber,
      verificationId: verificationId ?? this.verificationId,
      fullName: fullName ?? this.fullName,
      gender: gender ?? this.gender,
      email: email,
      password: password,
      emailCode: emailCode,
      isSending: isSending ?? this.isSending,
      isVerifying: isVerifying ?? this.isVerifying,
      notRegistered: notRegistered ?? this.notRegistered,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
        phoneNumber,
        verificationId,
        fullName,
        gender,
        email,
        password,
        emailCode,
        isSending,
        isVerifying,
        notRegistered,
        failure,
      ];
}

class PhoneAuthNotifier extends Notifier<PhoneAuthState> {
  @override
  PhoneAuthState build() => const PhoneAuthState();

  /// Starts a fresh flow. Everything but [phoneNumber] is set only by Register. Returns true when
  /// the code was sent and the OTP screen should open; false on failure, or when Android
  /// verified the number by itself and the owner is already signed in.
  Future<bool> sendCode({
    required String phoneNumber,
    String? fullName,
    String? gender,
    String? email,
    String? password,
    String? emailCode,
  }) async {
    state = PhoneAuthState(
      phoneNumber: phoneNumber,
      fullName: fullName,
      gender: gender,
      email: email,
      password: password,
      emailCode: emailCode,
      isSending: true,
    );
    var autoVerified = false;
    try {
      final verificationId = await ref.read(authRepositoryProvider).sendCode(
            phoneNumber: phoneNumber,
            onAutoVerified: (idToken) {
              autoVerified = true;
              _signIn(idToken);
            },
          );
      state = state.copyWith(verificationId: verificationId, isSending: false);
      return !autoVerified && verificationId.isNotEmpty;
    } on AppException catch (e) {
      state = state.copyWith(isSending: false, failure: Failure.fromException(e));
      return false;
    }
  }

  /// Confirms [smsCode] and signs in. Success needs no navigation: the router leaves the
  /// auth screens once [authProvider] is authenticated.
  Future<void> verify(String smsCode) async {
    final verificationId = state.verificationId;
    if (verificationId == null) return;
    state = state.copyWith(isVerifying: true, clearFailure: true);
    try {
      final idToken = await ref
          .read(authRepositoryProvider)
          .verifyCode(verificationId: verificationId, smsCode: smsCode);
      await _signIn(idToken);
    } on AppException catch (e) {
      state = state.copyWith(isVerifying: false, failure: Failure.fromException(e));
    }
  }

  /// Resends to the same number, keeping the registration details.
  Future<bool> resend() => sendCode(
        phoneNumber: state.phoneNumber,
        fullName: state.fullName,
        gender: state.gender,
        email: state.email,
        password: state.password,
        emailCode: state.emailCode,
      );

  Future<void> _signIn(String idToken) async {
    state = state.copyWith(isVerifying: true, clearFailure: true);
    try {
      await ref
          .read(authProvider.notifier)
          .signInWithIdToken(
            idToken: idToken,
            fullName: state.fullName,
            gender: state.gender,
            email: state.email,
            password: state.password,
            emailCode: state.emailCode,
          );
      state = state.copyWith(isVerifying: false);
    } on AppException catch (e) {
      state = state.copyWith(
        isVerifying: false,
        // #66 answers 404 not_found for a number with no Partner account (login only).
        notRegistered: e.code == 'not_found',
        failure: Failure.fromException(e),
      );
    }
  }
}

final phoneAuthProvider = NotifierProvider<PhoneAuthNotifier, PhoneAuthState>(PhoneAuthNotifier.new);
