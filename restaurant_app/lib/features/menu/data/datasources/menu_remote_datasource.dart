import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/food_model.dart';

class MenuRemoteDataSource {
  MenuRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static List<FoodModel> _parseFoods(Map<String, dynamic> body) =>
      (body['data'] as List<dynamic>)
          .map((json) => FoodModel.fromJson(json as Map<String, dynamic>))
          .toList();

  /// The last #21 reply for [restaurantId]; null when nothing is saved.
  List<FoodModel>? cachedFoods(String restaurantId) =>
      _cache.read(ApiEndpoints.ownerFoods(restaurantId), _parseFoods);

  /// #21 GET /menu/restaurants/{id}/foods/ → every dish of the owner's restaurant,
  /// switched-off ones included, in menu order. Another owner's id gives 404.
  Future<List<FoodModel>> getFoods(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.ownerFoods(restaurantId),
    );
    _cache.write(ApiEndpoints.ownerFoods(restaurantId), res.data);
    return _parseFoods(res.data!);
  });

  /// #22 POST /menu/restaurants/{id}/foods/ `{ name, base_price, food_type, description? }`
  /// → the new dish (inserted into `foods`, available straight away). Price ≤ 0 gives a
  /// [ValidationException] with `base_price` field errors; another owner's id gives 404.
  Future<FoodModel> createFood({
    required String restaurantId,
    required String name,
    required double basePrice,
    required String foodType,
    String description = '',
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.ownerFoods(restaurantId),
      data: {
        'name': name.trim(),
        'base_price': basePrice,
        'food_type': foodType,
        // Optional: sent as null, not "".
        'description': description.trim().isEmpty ? null : description.trim(),
      },
    );
    return FoodModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #126 PATCH /menu/restaurants/{id}/foods/{foodId}/ `{ name, base_price, food_type, description }`
  /// → the edited dish. An empty description clears it. Same field errors as #22 (plus
  /// `base_price` when it isn't above an admin-set discount); a dish not in this restaurant
  /// gives 404.
  Future<FoodModel> updateFood({
    required String restaurantId,
    required String foodId,
    required String name,
    required double basePrice,
    required String foodType,
    String description = '',
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.ownerFood(restaurantId, foodId),
      data: {
        'name': name.trim(),
        'base_price': basePrice,
        'food_type': foodType,
        'description': description.trim(),
      },
    );
    return FoodModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #23 PATCH /menu/restaurants/{id}/foods/{foodId}/availability/ `{ is_available }` → the dish.
  /// Updates `foods.is_available`; a dish not in this restaurant gives 404.
  Future<FoodModel> setAvailability({
    required String restaurantId,
    required String foodId,
    required bool isAvailable,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.foodAvailability(restaurantId, foodId),
      data: {'is_available': isAvailable},
    );
    return FoodModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #85 POST /menu/restaurants/{id}/foods/{foodId}/image/ (multipart `file`) → the dish with
  /// its new `image_url`. PNG/JPEG/WEBP/GIF up to 5 MB; a dish not in this restaurant gives 404.
  Future<FoodModel> uploadImage({
    required String restaurantId,
    required String foodId,
    required List<int> bytes,
    required String filename,
  }) => apiCall(() async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        bytes,
        filename: filename,
        contentType: DioMediaType.parse(_imageType(filename)),
      ),
    });
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.foodImage(restaurantId, foodId),
      data: form,
    );
    return FoodModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  static String _imageType(String filename) =>
      switch (filename.split('.').last.toLowerCase()) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };
}
