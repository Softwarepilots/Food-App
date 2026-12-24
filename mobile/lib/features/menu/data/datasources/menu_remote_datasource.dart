import 'package:dio/dio.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/food_model.dart';

/// TODO: dish-review writing has no endpoint in the contract yet (C11 recommendation).
class MenuRemoteDataSource {
  MenuRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static RestaurantMenuModel _parseMenu(Map<String, dynamic> body) =>
      RestaurantMenuModel.fromJson(body['data'] as Map<String, dynamic>);

  /// The last #19 reply for [restaurantId]; null when nothing is saved. Display only: the
  /// bill is always priced by the server (#107 / #24).
  RestaurantMenuModel? cachedRestaurantMenu(String restaurantId) =>
      _cache.read(ApiEndpoints.restaurantMenu(restaurantId), _parseMenu);

  /// #19 GET /menu/restaurants/{id}/menu/ → dishes grouped by menu category, each with its
  /// server-computed `pricing`, variants and add-ons. Unavailable dishes come back with
  /// `is_orderable: false` (shown, but ADD is hidden). Unlisted restaurants give 404.
  Future<RestaurantMenuModel> getRestaurantMenu(String restaurantId) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.restaurantMenu(restaurantId),
        );
        _cache.write(ApiEndpoints.restaurantMenu(restaurantId), res.data);
        return _parseMenu(res.data!);
      });

  /// #20 GET /menu/foods/{id}/reviews/ → the dish's reviews, newest first (first page).
  /// Only the reviewer's name is shared. A dish of an unlisted restaurant gives 404.
  Future<List<FoodReviewModel>> getFoodReviews(String foodId) => apiCall(
    () async {
      final res = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.foodReviews(foodId),
      );
      return (res.data!['data'] as List<dynamic>)
          .map((json) => FoodReviewModel.fromJson(json as Map<String, dynamic>))
          .toList();
    },
  );

  Future<FoodReviewModel> submitFoodReview({
    required String foodId,
    required int rating,
    String? comment,
  }) => throw const ServerException(
    'Not connected to the API yet.',
    code: 'not_implemented',
  );
}
