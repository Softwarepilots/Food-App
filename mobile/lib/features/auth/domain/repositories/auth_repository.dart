import '../../data/models/auth_result_model.dart';
import '../../data/models/user_model.dart';

abstract class AuthRepository {
  /// Starts Firebase phone verification for [phoneNumber]. Resolves with a verification ID
  /// once the SMS has been sent. On some Android devices Firebase can auto-verify without
  /// user input, completing the login immediately and calling [onAutoVerified] instead.
  /// [termsVersion] is the terms version the user just accepted; #66 records it.
  Future<String> sendLoginCode({
    required String phoneNumber,
    required Future<void> Function(AuthResultModel result) onAutoVerified,
    String? termsVersion,
  });

  /// Confirms the user-entered SMS code with Firebase, then exchanges the resulting ID
  /// token for Garuda's own tokens.
  Future<AuthResultModel> verifyLoginCode({
    required String verificationId,
    required String smsCode,
    String? fullName,
    String? termsVersion,
  });

  /// #1: sends an OTP to a *new* number for the Edit Profile phone-change flow (#8).
  /// Returns true if that number has no name on file yet (new account).
  Future<bool> requestOtp(String phoneNumber);

  Future<void> logout();

  Future<UserModel> getCurrentUser();

  /// The account saved by the last successful [getCurrentUser], or null.
  UserModel? cachedCurrentUser();

  /// [otp] is needed only when [phoneNumber] changes: the code #1 sent to the new number.
  Future<UserModel> updateProfile({
    required String fullName,
    required String phoneNumber,
    String? otp,
  });
}
