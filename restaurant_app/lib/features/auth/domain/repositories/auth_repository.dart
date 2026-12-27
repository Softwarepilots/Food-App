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
  /// [gender]) only on registration.
  Future<AuthResultModel> signIn({
    required String idToken,
    String? fullName,
    String? gender,
    String? termsVersion,
  });

  /// #4: email + password, for owners who have one. Saves the tokens.
  Future<AuthResultModel> login({
    required String email,
    required String password,
  });

  Future<void> forgotPassword(String email);

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  Future<void> logout();

  Future<UserModel> getCurrentUser();

  /// The account saved by the last successful [getCurrentUser], or null.
  UserModel? cachedCurrentUser();

  Future<UserModel> updateProfile({required String fullName, String? gender});
}
