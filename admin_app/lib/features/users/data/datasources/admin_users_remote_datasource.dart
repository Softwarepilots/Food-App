import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/admin_user_model.dart';

class AdminUsersRemoteDataSource {
  AdminUsersRemoteDataSource(this._dio);

  final Dio _dio;

  /// #48 GET /auth/admin/users/ `?role&search` → first page of `users` (newest first).
  /// The server does the filtering and substring search (name / email / phone).
  Future<PaginatedResult<AdminUserModel>> getUsers({
    String? role,
    String? search,
  }) => apiCall(() async {
    final query = search?.trim() ?? '';
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.adminUsers,
      queryParameters: {
        'role': ?role,
        if (query.isNotEmpty) 'search': query,
      },
    );
    final body = res.data!;
    final items = (body['data'] as List<dynamic>)
        .map((json) => AdminUserModel.fromJson(json as Map<String, dynamic>))
        .toList();
    final meta = body['meta'] as Map<String, dynamic>?;
    return PaginatedResult(
      items: items,
      meta: ApiMeta(
        count: meta?['count'] as int? ?? items.length,
        next: meta?['next'] as String?,
        previous: meta?['previous'] as String?,
      ),
    );
  });

  /// #49 PATCH /auth/admin/users/{id}/status/ `{ is_active }` → the updated user.
  /// The server writes an audit log row and refuses to deactivate the last admin (409).
  Future<AdminUserModel> setActive(String userId, bool isActive) => apiCall(
    () async {
      final res = await _dio.patch<Map<String, dynamic>>(
        ApiEndpoints.adminUserStatus(userId),
        data: {'is_active': isActive},
      );
      return AdminUserModel.fromJson(res.data!['data'] as Map<String, dynamic>);
    },
  );
}
