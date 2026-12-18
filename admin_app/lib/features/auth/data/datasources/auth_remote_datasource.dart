import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/user_model.dart';

class AuthRemoteDataSource {
  AuthRemoteDataSource(this._dio);

  final Dio _dio;

  /// #4 POST /auth/login/ `{ email, password }` → `{ user, access, refresh }`.
  /// Wrong credentials → [UnauthorizedException]. A non-admin or deactivated account →
  /// 403 [ServerException] with the server's message, and no tokens are issued.
  Future<AuthResultModel> login({
    required String email,
    required String password,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.login,
      // role: the server refuses non-admins with 403 and issues no tokens.
      data: {'email': email.trim(), 'password': password, 'role': 'admin'},
    );
    return AuthResultModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #6 POST /auth/logout/ `{ refresh }`: revokes this device's refresh token.
  Future<void> logout(String refreshToken) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.logout,
      data: {'refresh': refreshToken},
    );
  });

  /// #7 GET /auth/me/ → the signed-in user. The Splash uses it to check the stored
  /// session still works and still belongs to an admin.
  Future<UserModel> getCurrentUser() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.me);
    return UserModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
