import 'package:dio/dio.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/restaurant_model.dart';

class RestaurantRemoteDataSource {
  RestaurantRemoteDataSource(this._dio);

  final Dio _dio;

  /// #13 GET /restaurants/ → a page of approved, active restaurants, best rated first.
  /// Only filters that are set are sent ("" from a cleared chip counts as unset).
  /// [vegFilter] is `veg` or `non_veg`; `distance_km` comes back only with [lat] + [lng].
  Future<PaginatedResult<RestaurantModel>> getRestaurants({
    int page = 1,
    String? city,
    String? category,
    String? cuisine,
    String? search,
    double? lat,
    double? lng,
    bool onlyOpen = false,
    String? vegFilter,
  }) => apiCall(() async {
    String? set(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurants,
      queryParameters: {
        'page': page,
        'search': ?set(search),
        'category': ?set(category),
        'cuisine': ?set(cuisine),
        'city': ?set(city),
        'lat': ?lat,
        'lng': ?lng,
        if (onlyOpen) 'only_open': true,
        'veg': ?set(vegFilter),
      },
    );
    return _page(res.data!);
  });

  /// #15 GET /restaurants/{id}/ → the card plus description, delivery radius and the week's
  /// business hours (days without a row are closed). Unlisted restaurants give 404.
  Future<RestaurantModel> getRestaurantDetail(String id) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurant(id),
    );
    return RestaurantModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// TODO: ratings breakdown (part of the Restaurant Detail work).
  Future<RatingBreakdownModel> getRestaurantRatings(String id) =>
      throw const ServerException(
        'Not connected to the API yet.',
        code: 'not_implemented',
      );

  /// #14 GET /restaurants/categories/ → the Home category chips, in display order.
  Future<List<RestaurantCategoryModel>> getCategories() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurantCategories,
    );
    return (res.data!['data'] as List<dynamic>)
        .map(
          (json) =>
              RestaurantCategoryModel.fromJson(json as Map<String, dynamic>),
        )
        .toList();
  });

  /// #16 GET /restaurants/favorites/ → the customer's saved restaurants, most recently saved
  /// first. Restaurants that are no longer listed drop out.
  Future<PaginatedResult<RestaurantModel>> getFavorites({int page = 1}) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.favorites,
          queryParameters: {'page': page},
        );
        return _page(res.data!);
      });

  /// #17 POST / #18 DELETE /restaurants/{id}/favorite/ → the new `is_favorite`.
  /// Both are idempotent; a restaurant that isn't listed gives 404.
  Future<bool> setFavorite(String restaurantId, bool isFavorite) => apiCall(
    () async {
      final path = ApiEndpoints.favorite(restaurantId);
      final res = isFavorite
          ? await _dio.post<Map<String, dynamic>>(path)
          : await _dio.delete<Map<String, dynamic>>(path);
      return (res.data!['data'] as Map<String, dynamic>)['is_favorite'] as bool;
    },
  );

  static PaginatedResult<RestaurantModel> _page(Map<String, dynamic> body) {
    final items = (body['data'] as List<dynamic>)
        .map((json) => RestaurantModel.fromJson(json as Map<String, dynamic>))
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
  }
}
