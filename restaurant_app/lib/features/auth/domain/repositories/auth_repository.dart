import '../../data/models/user_model.dart';

abstract class AuthRepository {
  /// Sends the OTP via Firebase; resolves with a verification ID for [verifyCode]. On
  /// Android Firebase may verify on its own, in which case [onAutoVerified] receives the
  /// Firebase ID token instead.
  Future<String> sendCode({
    required String phoneNumber,
    required void Function(String idToken) onAutoVerified,
  });

  /// Confirms the SMS code with Firebase and returns its ID token.
  Future<String> verifyCode({
    required String verificationId,
    required String smsCode,
  });

  /// #66: swaps a Firebase ID token for Garuda tokens and saves them. [fullName] (and
  /// [gender], [email], [password] and [emailCode]) only on registration.
  Future<AuthResultModel> signIn({
    required String idToken,
    String? fullName,
    String? gender,
    String? email,
    String? password,
    String? emailCode,
  });

  /// #4: email + password, for owners who have one. Saves the tokens.
  Future<AuthResultModel> login({
    required String email,
    required String password,
    String? emailCode,
  });

  /// #121 / #122: proves the sign-up email before the phone OTP.
  Future<void> requestEmailCode(String email);

  Future<void> verifyEmailCode({required String email, required String code});

  Future<void> forgotPassword(String email);

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  Future<void> logout();

  Future<UserModel> getCurrentUser();

  Future<UserModel> updateProfile({required String fullName, String? gender});
}
