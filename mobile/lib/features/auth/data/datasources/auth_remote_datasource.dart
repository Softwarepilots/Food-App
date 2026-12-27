import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/auth_result_model.dart';
import '../models/user_model.dart';

/// Customer auth: MSG91 OTP Widget for login (Firebase Phone Auth kept in the
/// repo but currently unwired — see [firebaseLogin]), then #5-#8 with the
/// issued tokens.
class AuthRemoteDataSource {
  AuthRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  /// POST /auth/msg91/ `{ access_token, full_name? }` → `{ user, access, refresh }`.
  /// The server verifies the MSG91 access-token (SMS send+verify already done client-side
  /// by the widget SDK), signs in the customer or creates the `users` row for a new number,
  /// and stores the refresh token in `refresh_tokens`. An invalid/expired token →
  /// [UnauthorizedException].
  Future<AuthResultModel> msg91Login({
    required String accessToken,
    String? fullName,
  }) => apiCall(() async {
    final name = fullName?.trim() ?? '';
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.msg91Auth,
      data: {
        'access_token': accessToken,
        // Only new users send a name; "" would fail the server's name rule.
        if (name.isNotEmpty) 'full_name': name,
      },
    );
    return AuthResultModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// POST /auth/firebase/ `{ id_token, full_name? }` → `{ user, access, refresh }`.
  /// Not called by any screen right now (mobile uses MSG91 for login instead), kept so the
  /// Firebase path can be switched back to without rebuilding it.
  Future<AuthResultModel> firebaseLogin({
    required String idToken,
    String? fullName,
    String? termsVersion,
  }) => apiCall(() async {
    final name = fullName?.trim() ?? '';
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.firebaseAuth,
      data: {
        'id_token': idToken,
        // Only new users send a name; "" would fail the server's name rule.
        if (name.isNotEmpty) 'full_name': name,
        // The terms version just accepted on the agreement card (migration 0013).
        'terms_version': ?termsVersion,
      },
    );
    return AuthResultModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #1 POST /auth/otp/request/ `{ phone_number }` → `{ is_new_user }`.
  /// Only used by Edit Profile (#8) to verify a *new* number before changing it — login
  /// goes through Firebase instead. The server inserts a hashed code into `otp_requests`
  /// and sends it by SMS (in local dev it only logs `DEV OTP for <phone>: <code>`).
  /// A partner's number → [ValidationException]; too many requests, or Redis down → 429.
  Future<bool> requestOtp(String phoneNumber) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.otpRequest,
      data: {'phone_number': phoneNumber.trim()},
    );
    return (res.data!['data'] as Map<String, dynamic>)['is_new_user'] as bool;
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
    _cache.write(ApiEndpoints.me, res.data);
    return UserModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// The last #7 reply saved on the phone (wiped on logout), so a launch without a
  /// connection can stay signed in.
  UserModel? cachedCurrentUser() => _cache.read(
    ApiEndpoints.me,
    (body) => UserModel.fromJson(body['data'] as Map<String, dynamic>),
  );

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
