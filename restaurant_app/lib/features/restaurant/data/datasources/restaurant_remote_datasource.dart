import 'package:dio/dio.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/business_hours_model.dart';
import '../models/restaurant_document_model.dart';
import '../models/restaurant_model.dart';
import '../models/schedule_model.dart';

class RestaurantRemoteDataSource {
  RestaurantRemoteDataSource(this._dio, {ApiCache? cache}) : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static List<RestaurantModel> _parseMine(Map<String, dynamic> body) => (body['data'] as List<dynamic>)
      .map((json) => RestaurantModel.fromJson(json as Map<String, dynamic>))
      .toList();

  /// The last #31 reply, for an instant start; null when nothing is saved.
  List<RestaurantModel>? cachedMyRestaurants() => _cache.read(ApiEndpoints.myRestaurants, _parseMine);

  /// An update returns the whole restaurant: keep the saved #31 reply in step with it, so
  /// the next launch doesn't flash the old value (e.g. Active/Offline) first.
  RestaurantModel _savedRestaurant(Map<String, dynamic> body) {
    final json = body['data'] as Map<String, dynamic>;
    _cache.write(ApiEndpoints.myRestaurants, {
      'success': true,
      'data': [json],
    });
    return RestaurantModel.fromJson(json);
  }

  /// The last #35 reply for [restaurantId]; null when nothing is saved.
  List<BusinessHoursEntry>? cachedBusinessHours(String restaurantId) =>
      _cache.read(ApiEndpoints.businessHours(restaurantId), _parseHours);

  /// #31 GET /restaurants/mine/ → 0 or 1 restaurants (`restaurants.owner_id` is unique).
  /// An empty list sends the owner to the Setup screen.
  Future<List<RestaurantModel>> getMyRestaurants() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.myRestaurants,
    );
    _cache.write(ApiEndpoints.myRestaurants, res.data);
    return _parseMine(res.data!);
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
    return _savedRestaurant(res.data!);
  });

  /// #72 PATCH /restaurants/{id}/location/ `{ address_line, city, latitude, longitude }` → the
  /// updated restaurant. Owner-only (another owner's id gives 404). Coordinates go as 6-decimal
  /// strings: the columns are numeric(9,6), and strings keep doubles from adding noise.
  Future<RestaurantModel> updateLocation({
    required String restaurantId,
    required String addressLine,
    required String city,
    required double latitude,
    required double longitude,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.restaurantLocation(restaurantId),
      data: {
        'address_line': addressLine,
        'city': city,
        'latitude': latitude.toStringAsFixed(6),
        'longitude': longitude.toStringAsFixed(6),
      },
    );
    return _savedRestaurant(res.data!);
  });

  /// #106 PATCH /restaurants/{id}/delivery-radius/ `{ delivery_radius_km }` → the updated
  /// restaurant. [km] is 1-30 (sent with one decimal: the column is numeric(4,1)) or null
  /// for no limit. Customers farther away stop seeing the restaurant in their list (#13).
  Future<RestaurantModel> updateDeliveryRadius({
    required String restaurantId,
    required double? km,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.restaurantDeliveryRadius(restaurantId),
      data: {'delivery_radius_km': km == null ? null : double.parse(km.toStringAsFixed(1))},
    );
    return _savedRestaurant(res.data!);
  });

  /// #35 GET /restaurants/{id}/business-hours/ → the stored `business_hours` rows,
  /// Monday (0) first. Days with no row are closed; the screen fills them in.
  Future<List<BusinessHoursEntry>> getBusinessHours(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.businessHours(restaurantId));
    _cache.write(ApiEndpoints.businessHours(restaurantId), res.data);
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
    _cache.write(ApiEndpoints.businessHours(restaurantId), res.data);
    return _parseHours(res.data!);
  });

  /// The last #128 reply for [restaurantId]; null when nothing is saved.
  ScheduleModel? cachedSchedule(String restaurantId) =>
      _cache.read(ApiEndpoints.restaurantSchedule(restaurantId), _parseSchedule);

  /// #128 GET /restaurants/{id}/schedule/ → the meal slots and open weekdays.
  Future<ScheduleModel> getSchedule(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.restaurantSchedule(restaurantId));
    _cache.write(ApiEndpoints.restaurantSchedule(restaurantId), res.data);
    return _parseSchedule(res.data!);
  });

  /// #129 PUT /restaurants/{id}/schedule/ `{ open_days, slots: [4] }` → the saved schedule.
  /// No slot switched on, or closing before opening → [ValidationException].
  Future<ScheduleModel> saveSchedule(String restaurantId, ScheduleModel schedule) => apiCall(() async {
    final res = await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.restaurantSchedule(restaurantId),
      data: schedule.toJson(),
    );
    _cache.write(ApiEndpoints.restaurantSchedule(restaurantId), res.data);
    return _parseSchedule(res.data!);
  });

  /// #130 GET /restaurants/{id}/special-days/ → holidays and special timings, soonest first.
  Future<List<SpecialDayModel>> getSpecialDays(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.specialDays(restaurantId));
    return [
      for (final json in res.data!['data'] as List<dynamic>)
        SpecialDayModel.fromJson(json as Map<String, dynamic>),
    ];
  });

  /// #131 PUT /restaurants/{id}/special-days/{day}/ → the saved date (added or replaced).
  Future<SpecialDayModel> saveSpecialDay(String restaurantId, SpecialDayModel day) => apiCall(() async {
    final res = await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.specialDay(restaurantId, SpecialDayModel.dayKey(day.day)),
      data: day.toJson(),
    );
    return SpecialDayModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #132 DELETE /restaurants/{id}/special-days/{day}/: the usual hours apply again.
  Future<void> deleteSpecialDay(String restaurantId, DateTime day) => apiCall(() async {
    await _dio.delete<Map<String, dynamic>>(ApiEndpoints.specialDay(restaurantId, SpecialDayModel.dayKey(day)));
  });

  /// #133 PATCH /restaurants/{id}/pause/ → the updated restaurant. Send [busyMinutes] and/or
  /// [closedUntil] (only the keys given in [fields]); null ends that pause.
  Future<RestaurantModel> setPause(
    String restaurantId, {
    required Set<String> fields,
    int? busyMinutes,
    DateTime? closedUntil,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.restaurantPause(restaurantId),
      data: {
        if (fields.contains('busy_minutes')) 'busy_minutes': busyMinutes,
        if (fields.contains('closed_until')) 'closed_until': closedUntil?.toUtc().toIso8601String(),
      },
    );
    return _savedRestaurant(res.data!);
  });

  static ScheduleModel _parseSchedule(Map<String, dynamic> body) =>
      ScheduleModel.fromJson(body['data'] as Map<String, dynamic>);

  /// #53 GET /restaurants/{id}/documents/ → the owner's FSSAI / PAN / GSTIN documents
  /// (`restaurant_documents` rows) with short-lived signed `file_url`s.
  Future<List<RestaurantDocumentModel>> getDocuments(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.restaurantDocuments(restaurantId));
    return (res.data!['data'] as List<dynamic>)
        .map((json) => RestaurantDocumentModel.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  /// #54 POST /restaurants/{id}/documents/ (multipart: document_type, document_number,
  /// expiry_date for FSSAI, file) → the stored document, `pending` admin review.
  /// The server keeps the file in the private Supabase bucket and upserts one row per type,
  /// so uploading the same type again replaces it. Bad number/file/expiry → [ValidationException].
  Future<RestaurantDocumentModel> uploadDocument(String restaurantId, DocumentUpload upload) => apiCall(() async {
    final expiry = upload.expiryDate;
    final form = FormData.fromMap({
      'document_type': upload.type.apiValue,
      'document_number': upload.documentNumber.trim().toUpperCase(),
      if (expiry != null)
        'expiry_date':
            '${expiry.year.toString().padLeft(4, '0')}-${expiry.month.toString().padLeft(2, '0')}-${expiry.day.toString().padLeft(2, '0')}',
      // The server checks the file's bytes, so no content type is sent.
      'file': MultipartFile.fromBytes(upload.file.bytes, filename: upload.file.fileName),
    });
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.restaurantDocuments(restaurantId),
      data: form,
      options: Options(sendTimeout: AppConstants.uploadTimeout, receiveTimeout: AppConstants.uploadTimeout),
    );
    return RestaurantDocumentModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  static List<BusinessHoursEntry> _parseHours(Map<String, dynamic> body) => (body['data'] as List<dynamic>)
      .map((json) => BusinessHoursEntry.fromJson(json as Map<String, dynamic>))
      .toList();
}
