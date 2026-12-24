import 'package:dio/dio.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/restaurant_model.dart';

class RestaurantRemoteDataSource {
  RestaurantRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  /// The saved-reply key for #13's first page, or null for a list not worth keeping
  /// (a search or the narrower filters). The pin is rounded to ~100 m so a phone that
  /// moved a few metres still finds its list.
  static String? _listKey({
    String? city,
    String? category,
    String? cuisine,
    String? search,
    double? lat,
    double? lng,
    bool onlyOpen = false,
    String? vegFilter,
  }) {
    bool set(String? v) => v != null && v.trim().isNotEmpty;
    if (set(search) || set(cuisine) || set(vegFilter) || onlyOpen) return null;
    return '${ApiEndpoints.restaurants}?city=${city?.trim() ?? ''}'
        '&category=${category?.trim() ?? ''}'
        '&lat=${lat?.toStringAsFixed(3) ?? ''}&lng=${lng?.toStringAsFixed(3) ?? ''}';
  }

  /// The last first page of #13 for these filters; null when nothing is saved (or the
  /// filters are never saved, see [_listKey]).
  PaginatedResult<RestaurantModel>? cachedRestaurants({
    String? city,
    String? category,
    String? cuisine,
    String? search,
    double? lat,
    double? lng,
    bool onlyOpen = false,
    String? vegFilter,
  }) {
    final key = _listKey(
      city: city,
      category: category,
      cuisine: cuisine,
      search: search,
      lat: lat,
      lng: lng,
      onlyOpen: onlyOpen,
      vegFilter: vegFilter,
    );
    return key == null ? null : _cache.read(key, _page);
  }

  static RestaurantModel _parseDetail(Map<String, dynamic> body) =>
      RestaurantModel.fromJson(body['data'] as Map<String, dynamic>);

  static List<RestaurantCategoryModel> _parseCategories(
    Map<String, dynamic> body,
  ) => (body['data'] as List<dynamic>)
      .map(
        (json) =>
            RestaurantCategoryModel.fromJson(json as Map<String, dynamic>),
      )
      .toList();

  /// The last #15 / #14 / #16 (first page) replies; null when nothing is saved.
  RestaurantModel? cachedRestaurantDetail(String id) =>
      _cache.read(ApiEndpoints.restaurant(id), _parseDetail);
  List<RestaurantCategoryModel>? cachedCategories() =>
      _cache.read(ApiEndpoints.restaurantCategories, _parseCategories);
  PaginatedResult<RestaurantModel>? cachedFavorites() =>
      _cache.read(ApiEndpoints.favorites, _page);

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
    final key = _listKey(
      city: city,
      category: category,
      cuisine: cuisine,
      search: search,
      lat: lat,
      lng: lng,
      onlyOpen: onlyOpen,
      vegFilter: vegFilter,
    );
    if (page == 1 && key != null) _cache.write(key, res.data);
    return _page(res.data!);
  });

  /// #15 GET /restaurants/{id}/ → the card plus description, delivery radius and the week's
  /// business hours (days without a row are closed). Unlisted restaurants give 404.
  Future<RestaurantModel> getRestaurantDetail(String id) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurant(id),
    );
    _cache.write(ApiEndpoints.restaurant(id), res.data);
    return _parseDetail(res.data!);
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
    _cache.write(ApiEndpoints.restaurantCategories, res.data);
    return _parseCategories(res.data!);
  });

  /// #16 GET /restaurants/favorites/ → the customer's saved restaurants, most recently saved
  /// first. Restaurants that are no longer listed drop out.
  Future<PaginatedResult<RestaurantModel>> getFavorites({int page = 1}) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.favorites,
          queryParameters: {'page': page},
        );
        if (page == 1) _cache.write(ApiEndpoints.favorites, res.data);
        return _page(res.data!);
      });

  /// #17 POST / #18 DELETE /restaurants/{id}/favorite/ → the new `is_favorite`.
  /// Both are idempotent; a restaurant that isn't listed gives 404.
  Future<bool> setFavorite(String restaurantId, bool isFavorite) =>
      apiCall(() async {
        final path = ApiEndpoints.favorite(restaurantId);
        final res = isFavorite
            ? await _dio.post<Map<String, dynamic>>(path)
            : await _dio.delete<Map<String, dynamic>>(path);
        final saved =
            (res.data!['data'] as Map<String, dynamic>)['is_favorite'] as bool;
        if (!saved) _dropSavedFavorite(restaurantId);
        return saved;
      });

  /// Removes an unsaved restaurant from the saved #16 reply, so reopening Favourites
  /// doesn't show it again until the fresh list arrives.
  void _dropSavedFavorite(String restaurantId) {
    final body = _cache.read(ApiEndpoints.favorites, (body) => body);
    if (body == null) return;
    _cache.write(ApiEndpoints.favorites, {
      ...body,
      'data': [
        for (final item in body['data'] as List<dynamic>)
          if ((item as Map<String, dynamic>)['id'] != restaurantId) item,
      ],
    });
  }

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
