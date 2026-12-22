import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/food_menu_model.dart';

class FoodMenuAdminRemoteDataSource {
  FoodMenuAdminRemoteDataSource(this._dio);

  final Dio _dio;

  /// #79 GET /menu/admin/restaurants/{id}/foods/ → categories + every dish.
  Future<FoodMenuModel> getMenu(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.adminMenu(restaurantId));
    return FoodMenuModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #80 POST /menu/admin/restaurants/{id}/foods/ → the new dish. Audited.
  Future<AdminFoodModel> createFood(String restaurantId, Map<String, dynamic> body) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(ApiEndpoints.adminMenu(restaurantId), data: body);
    return AdminFoodModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #81 PATCH /menu/admin/foods/{id}/ → the updated dish. Only sent fields change. Audited.
  Future<AdminFoodModel> updateFood(String foodId, Map<String, dynamic> body) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(ApiEndpoints.adminFood(foodId), data: body);
    return AdminFoodModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #82 DELETE /menu/admin/foods/{id}/. Audited.
  Future<void> deleteFood(String foodId) => apiCall(() => _dio.delete<void>(ApiEndpoints.adminFood(foodId)));

  /// #83 POST /menu/admin/foods/{id}/image/ (multipart `file`) → the dish with its new image_url.
  Future<AdminFoodModel> uploadImage(String foodId, List<int> bytes, String filename, String contentType) =>
      apiCall(() async {
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(bytes, filename: filename, contentType: DioMediaType.parse(contentType)),
        });
        final res = await _dio.post<Map<String, dynamic>>(ApiEndpoints.adminFoodImage(foodId), data: form);
        return AdminFoodModel.fromJson(res.data!['data'] as Map<String, dynamic>);
      });

  /// #84 POST /menu/admin/restaurants/{id}/categories/ → the new category. Duplicate names give 409.
  Future<MenuCategoryModel> createCategory(String restaurantId, String name) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.adminMenuCategories(restaurantId),
      data: {'name': name},
    );
    return MenuCategoryModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
