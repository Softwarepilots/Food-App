import 'package:dio/dio.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/business_hours_model.dart';
import '../models/restaurant_model.dart';

class RestaurantRemoteDataSource {
  RestaurantRemoteDataSource(this._dio);

  final Dio _dio;

  /// #31 GET /restaurants/mine/ → 0 or 1 restaurants (`restaurants.owner_id` is unique).
  /// An empty list sends the owner to the Setup screen.
  Future<List<RestaurantModel>> getMyRestaurants() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.myRestaurants,
    );
    return (res.data!['data'] as List<dynamic>)
        .map((json) => RestaurantModel.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  /// #32 POST /restaurants/ (Setup screen) → the new restaurant, `pending` admin approval
  /// and not accepting orders. The server inserts one `restaurants` row with
  /// `owner_id` = the logged-in owner; a second attempt returns 409 `conflict`.
  Future<RestaurantModel> createRestaurant({
    required String name,
    required String description,
    required String addressLine,
    required String city,
    required double latitude,
    required double longitude,
    required String panNumber,
    required String fssaiNumber,
    required String shopLicenseNumber,
    String? gstNumber,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.restaurants,
      data: {
        'name': name.trim(),
        // Optional fields go as null, not "" (the DB checks the GST format when present).
        'description': description.trim().isEmpty ? null : description.trim(),
        'address_line': addressLine.trim(),
        'city': city.trim(),
        'latitude': latitude,
        'longitude': longitude,
        'pan_number': panNumber.trim().toUpperCase(),
        'fssai_number': fssaiNumber.trim(),
        'shop_license_number': shopLicenseNumber.trim(),
        'gst_number': (gstNumber == null || gstNumber.trim().isEmpty)
            ? null
            : gstNumber.trim().toUpperCase(),
      },
    );
    return RestaurantModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #34 PATCH /restaurants/{id}/status/ `{ is_accepting_orders }` → the updated restaurant.
  /// The server updates `restaurants.is_accepting_orders` on the owner's own restaurant
  /// (another owner's id gives 404). Turning it on before admin approval gives 409 `conflict`.
  /// [isActive] is admin-only and is not sent: the server ignores it from owners.
  Future<RestaurantModel> updateStatus({
    required String restaurantId,
    bool? isActive,
    bool? isAcceptingOrders,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.restaurantStatus(restaurantId),
      data: {'is_accepting_orders': isAcceptingOrders},
    );
    return RestaurantModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #35 GET /restaurants/{id}/business-hours/ → the stored `business_hours` rows,
  /// Monday (0) first. Days with no row are closed; the screen fills them in.
  Future<List<BusinessHoursEntry>> getBusinessHours(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.businessHours(restaurantId));
    return _parseHours(res.data!);
  });

  /// #36 PUT /restaurants/{id}/business-hours/ `{ entries: [7 days] }` → the saved week.
  /// Replaces the whole week in one transaction (upsert into `business_hours`).
  /// Equal opening/closing on an open day → [ValidationException]; overnight hours are fine.
  Future<List<BusinessHoursEntry>> updateBusinessHours(
    String restaurantId,
    List<BusinessHoursEntry> entries,
  ) => apiCall(() async {
    final res = await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.businessHours(restaurantId),
      data: {'entries': [for (final e in entries) e.toJson()]},
    );
    return _parseHours(res.data!);
  });

  static List<BusinessHoursEntry> _parseHours(Map<String, dynamic> body) => (body['data'] as List<dynamic>)
      .map((json) => BusinessHoursEntry.fromJson(json as Map<String, dynamic>))
      .toList();
}
