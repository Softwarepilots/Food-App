import 'package:dio/dio.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/food_model.dart';

/// TODO: dish-review writing has no endpoint in the contract yet (C11 recommendation).
class MenuRemoteDataSource {
  MenuRemoteDataSource(this._dio);

  final Dio _dio;

  /// #19 GET /menu/restaurants/{id}/menu/ → dishes grouped by menu category, each with its
  /// server-computed `pricing`, variants and add-ons. Unavailable dishes come back with
  /// `is_orderable: false` (shown, but ADD is hidden). Unlisted restaurants give 404.
  Future<RestaurantMenuModel> getRestaurantMenu(String restaurantId) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.restaurantMenu(restaurantId),
        );
        return RestaurantMenuModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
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
