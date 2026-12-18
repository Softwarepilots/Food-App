import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/user_model.dart';

class AuthRemoteDataSource {
  AuthRemoteDataSource(this._dio);

  final Dio _dio;

  /// #4 POST /auth/login/ → `{ user, access, refresh }`.
  /// `role` makes the server refuse customer, owner and admin accounts with 403
  /// ("This account does not have access to this app.") and issue no tokens (N10).
  Future<AuthResultModel> login({
    required String email,
    required String password,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.login,
      data: {
        'email': email.trim(),
        'password': password,
        'role': 'delivery_partner',
      },
    );
    return AuthResultModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #3 POST /auth/register/ → `{ user, access, refresh }` (HTTP 201). Creates a
  /// `delivery_partner` user with no rider profile yet, so the router shows Setup.
  /// A duplicate email/phone is a [ValidationException] with field errors.
  Future<AuthResultModel> register({
    required String email,
    required String phoneNumber,
    required String fullName,
    required String password,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.register,
      data: {
        'email': email.trim(),
        'phone_number': phoneNumber.trim(),
        'full_name': fullName.trim(),
        'password': password,
        'role': 'delivery_partner',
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

  /// #7 GET /auth/me/ → the signed-in user (D1 Splash restores the session with it).
  Future<UserModel> getCurrentUser() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.me);
    return UserModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
