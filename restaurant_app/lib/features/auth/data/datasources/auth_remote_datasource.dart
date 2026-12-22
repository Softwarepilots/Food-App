import 'package:dio/dio.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/user_model.dart';

/// TODO: write the remaining API call (GET /auth/me/).
class AuthRemoteDataSource {
  AuthRemoteDataSource(this._dio);

  final Dio _dio;

  /// #4 POST /auth/login/ → `{ user, access, refresh }`.
  /// The server checks the password against `users`, stamps `users.last_login_at`
  /// and stores a hash of the refresh token in `refresh_tokens`.
  /// An admin or rider account → 403 `permission_denied` ("This account does not have access
  /// to this app."), so only restaurant owners get past Login.
  Future<AuthResultModel> login({
    required String email,
    required String password,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.login,
      // role: the server refuses admin/rider accounts with 403 and issues no tokens.
      data: {
        'email': email.trim(),
        'password': password,
        'role': 'restaurant_owner',
      },
    );
    return AuthResultModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #3 POST /auth/register/ → `{ user, access, refresh }` (HTTP 201).
  /// The server inserts a `users` row (role `restaurant_owner`, argon2 `password_hash`)
  /// and stores a hash of the refresh token in `refresh_tokens`, so the owner is
  /// logged in straight away. A duplicate email/phone comes back as a
  /// [ValidationException] with `email` / `phone_number` field errors.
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
        // This app only ever creates restaurant owners; the server rejects any other self-signup role.
        'role': 'restaurant_owner',
      },
    );
    return AuthResultModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #6 POST /auth/logout/ `{ refresh }` → `null`.
  /// The server stamps `refresh_tokens.revoked_at` on this device's token only, so the
  /// owner's other devices stay signed in. Needs the Bearer access token too: the server
  /// only revokes a refresh token that belongs to the signed-in user.
  /// #77 POST /auth/password/forgot/ → always `null`. Emails a 6-digit code when the email
  /// belongs to an active restaurant_owner account; the answer is the same either way.
  Future<void> forgotPassword(String email) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.forgotPassword,
      data: {'email': email.trim(), 'role': 'restaurant_owner'},
    );
  });

  /// #78 POST /auth/password/reset/ → `null`. A wrong or expired code is a 400 with a `code`
  /// field error; success signs the account out on every device.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.resetPassword,
      data: {
        'email': email.trim(),
        'code': code.trim(),
        'new_password': newPassword,
        'role': 'restaurant_owner',
      },
    );
  });

  Future<void> logout(String refreshToken) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.logout,
      data: {'refresh': refreshToken},
    );
  });

  Future<UserModel> getCurrentUser() => throw const ServerException(
    'Not connected to the API yet.',
    code: 'not_implemented',
  );
}
