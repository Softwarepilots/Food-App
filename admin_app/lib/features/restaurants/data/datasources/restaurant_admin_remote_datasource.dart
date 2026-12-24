import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/restaurant_admin_model.dart';
import '../models/restaurant_document_model.dart';
import '../models/restaurant_category_model.dart';

class RestaurantAdminRemoteDataSource {
  RestaurantAdminRemoteDataSource(this._dio);

  final Dio _dio;

  /// #45 GET /restaurants/admin/all/ `?approval_status` → first page, newest first.
  /// `pageSize` (max 100) lets the Food Menus picker load a bigger first page.
  Future<PaginatedResult<RestaurantAdminModel>> getRestaurants({
    String? approvalStatus,
    int? pageSize,
  }) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.adminRestaurants,
      queryParameters: {'approval_status': ?approvalStatus, 'page_size': ?pageSize},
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

  /// #55 GET /restaurants/admin/{id}/documents/ → the files the owner uploaded, each with
  /// links that expire. Empty when nothing was uploaded.
  Future<List<RestaurantDocumentModel>> getDocuments(String restaurantId) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.restaurantDocuments(restaurantId),
        );
        return (res.data!['data'] as List<dynamic>)
            .map(
              (json) => RestaurantDocumentModel.fromJson(
                json as Map<String, dynamic>,
              ),
            )
            .toList();
      });

  /// #56 POST .../documents/{id}/approve/ → the document, now `approved`. Audited. A document that
  /// was replaced since it was loaded gives 409.
  Future<RestaurantDocumentModel> approveDocument(
    String restaurantId,
    RestaurantDocumentModel document,
  ) => _decide(ApiEndpoints.approveDocument(restaurantId, document.id), {
    'updated_at': document.updatedAt,
  });

  /// #57 POST .../documents/{id}/reject/ `{ reason }` → the document, now `rejected`. Like #56.
  Future<RestaurantDocumentModel> rejectDocument(
    String restaurantId,
    RestaurantDocumentModel document,
    String reason,
  ) => _decide(ApiEndpoints.rejectDocument(restaurantId, document.id), {
    'updated_at': document.updatedAt,
    'reason': reason.trim(),
  });

  Future<RestaurantDocumentModel> _decide(
    String path,
    Map<String, dynamic> data,
  ) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(path, data: data);
    return RestaurantDocumentModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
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

  /// #63 PATCH /restaurants/{id}/commission/ `{ commission_rate_percent, packing_charge? }` → the row,
  /// new rate. `packing_charge` (₹0–500) is only sent when given. Audited the same way as approve/reject.
  Future<RestaurantAdminModel> setCommission(
    String restaurantId,
    double rate, {
    double? packingCharge,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.restaurantCommission(restaurantId),
      data: {'commission_rate_percent': rate, 'packing_charge': ?packingCharge},
    );
    return RestaurantAdminModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });

  /// #86 GET /restaurants/admin/{id}/categories/ → every Home category, `selected` for this restaurant.
  Future<List<RestaurantCategoryModel>> getCategories(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.restaurantCategories(restaurantId));
    return (res.data!['data'] as List<dynamic>)
        .map((json) => RestaurantCategoryModel.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  /// #87 PUT /restaurants/admin/{id}/categories/ `{category_ids}` → the same list, updated. Replaces
  /// the whole set. Audited.
  Future<List<RestaurantCategoryModel>> setCategories(String restaurantId, List<String> categoryIds) =>
      apiCall(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          ApiEndpoints.restaurantCategories(restaurantId),
          data: {'category_ids': categoryIds},
        );
        return (res.data!['data'] as List<dynamic>)
            .map((json) => RestaurantCategoryModel.fromJson(json as Map<String, dynamic>))
            .toList();
      });
}
