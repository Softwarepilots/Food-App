import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/restaurant_admin_model.dart';

class RestaurantAdminRemoteDataSource {
  RestaurantAdminRemoteDataSource(this._dio);

  final Dio _dio;

  /// #45 GET /restaurants/admin/all/ `?approval_status` → first page, newest first.
  Future<PaginatedResult<RestaurantAdminModel>> getRestaurants({
    String? approvalStatus,
  }) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.adminRestaurants,
      queryParameters: {'approval_status': ?approvalStatus},
    );
    final body = res.data!;
    final items = (body['data'] as List<dynamic>)
        .map(
          (json) => RestaurantAdminModel.fromJson(json as Map<String, dynamic>),
        )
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

  /// #46 POST /restaurants/{id}/approve/ → the row, now `approved`. The server writes an
  /// `admin_audit_logs` row in the same transaction; a restaurant that isn't pending gives 409.
  Future<RestaurantAdminModel> approve(String restaurantId) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.approveRestaurant(restaurantId),
        );
        return RestaurantAdminModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });

  /// #47 POST /restaurants/{id}/reject/ `{ reason }` → the row, now `rejected`. Audited like #46.
  Future<RestaurantAdminModel> reject(String restaurantId, String reason) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.rejectRestaurant(restaurantId),
          data: {'reason': reason.trim()},
        );
        return RestaurantAdminModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });

  /// #63 PATCH /restaurants/{id}/commission/ `{ commission_rate_percent }` → the row, new rate.
  /// Audited the same way as approve/reject.
  Future<RestaurantAdminModel> setCommission(
    String restaurantId,
    double rate,
  ) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.restaurantCommission(restaurantId),
      data: {'commission_rate_percent': rate},
    );
    return RestaurantAdminModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });
}
