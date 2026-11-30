import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/auth_result_model.dart';
import '../models/user_model.dart';

/// Customer auth: phone + OTP only (#1, #2), then #5-#8 with the issued tokens.
class AuthRemoteDataSource {
  AuthRemoteDataSource(this._dio);

  final Dio _dio;

  /// #1 POST /auth/otp/request/ `{ phone_number }` → `{ is_new_user }`.
  /// The server inserts a hashed code into `otp_requests` and sends it by SMS
  /// (in local dev it only logs `DEV OTP for <phone>: <code>` in the API terminal).
  /// A partner's number → [ValidationException]; too many requests, or Redis down → 429.
  Future<bool> requestOtp(String phoneNumber) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.otpRequest,
      data: {'phone_number': phoneNumber.trim()},
    );
    return (res.data!['data'] as Map<String, dynamic>)['is_new_user'] as bool;
  });

  /// #2 POST /auth/otp/verify/ `{ phone_number, otp, full_name? }` → `{ user, access, refresh }`.
  /// The server checks the hashed code in `otp_requests` (a wrong code counts an attempt;
  /// too many → request a new OTP), marks it used, signs in the customer or creates the
  /// `users` row for a new number, and stores the refresh token in `refresh_tokens`.
  /// A wrong or expired code → [ValidationException] on `otp`.
  Future<AuthResultModel> verifyOtp({
    required String phoneNumber,
    required String otp,
    String? fullName,
  }) => apiCall(() async {
    final name = fullName?.trim() ?? '';
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.otpVerify,
      data: {
        'phone_number': phoneNumber.trim(),
        'otp': otp.trim(),
        // Only new users send a name; "" would fail the server's name rule.
        if (name.isNotEmpty) 'full_name': name,
      },
    );
    return AuthResultModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #6 POST /auth/logout/ `{ refresh }`: revokes this device's refresh token
  /// (`refresh_tokens.revoked_at`). The repository clears local storage either way.
  Future<void> logout(String refreshToken) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.logout,
      data: {'refresh': refreshToken},
    );
  });

  /// #7 GET /auth/me/ → the signed-in user, read from `users`. The Splash calls it
  /// to restore a saved session. An expired access token is refreshed once by the
  /// interceptor; if that fails, storage is cleared and the user goes to Phone Entry.
  Future<UserModel> getCurrentUser() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.me);
    return UserModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #8 PATCH /auth/me/ `{ full_name, phone_number, otp? }` → the updated user.
  /// The phone number is the login, so a *different* number also needs [otp]: the code
  /// #1 sent to the new number. A number already in use → field error on `phone_number`.
  Future<UserModel> updateProfile({
    required String fullName,
    required String phoneNumber,
    String? otp,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.me,
      data: {
        'full_name': fullName.trim(),
        'phone_number': phoneNumber.trim(),
        'otp': ?otp?.trim(),
      },
    );
    return UserModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
