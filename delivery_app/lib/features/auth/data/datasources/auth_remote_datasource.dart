import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/user_model.dart';

/// Garuda Pilot signs in with phone + OTP: Firebase sends and checks the SMS code on the
/// device ([FirebasePhoneAuthDataSource]), then #66 swaps the Firebase ID token for
/// Garuda's own tokens.
class AuthRemoteDataSource {
  AuthRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  /// #66 POST /auth/firebase/ `{ id_token, role: "delivery_partner", full_name?, gender? }`
  /// → `{ user, access, refresh }`.
  ///
  /// Login sends no name. A number with no Pilot account then gets a 404 (`not_found`),
  /// which the login screen turns into "Register here". Registration sends the name (and
  /// gender), which creates the account; the router then shows Setup. A number that
  /// belongs to a customer or restaurant account is a 403.
  Future<AuthResultModel> firebaseLogin({
    required String idToken,
    String? fullName,
    String? gender,
    String? termsVersion,
  }) => apiCall(() async {
    final name = fullName?.trim() ?? '';
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.firebaseAuth,
      data: {
        'id_token': idToken,
        'role': 'delivery_partner',
        // "" would fail the server's name rule, so only registration sends it.
        if (name.isNotEmpty) 'full_name': name,
        'gender': ?gender,
        // The terms version just accepted on Register's agreement card (migration 0013).
        'terms_version': ?termsVersion,
      },
    );
    return AuthResultModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #6 POST /auth/logout/ `{ refresh }` → revokes this device's refresh token only.
  Future<void> logout(String refreshToken) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.logout,
      data: {'refresh': refreshToken},
    );
  });

  /// #7 GET /auth/me/ → the signed-in user (Splash restores the session with it).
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

  /// #8 PATCH /auth/me/ `{ full_name, gender }` → the updated user (Profile → Personal
  /// Details). The phone number is the login identity, so it isn't editable here.
  Future<UserModel> updateProfile({
    required String fullName,
    String? gender,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.me,
      data: {'full_name': fullName.trim(), 'gender': ?gender},
    );
    return UserModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
