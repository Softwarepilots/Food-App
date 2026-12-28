import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/place_address_model.dart';

/// Map pin → address text. First the Garuda API (#122, Google's data, which knows the
/// villages OpenStreetMap misses, e.g. Keezhakasakudy); if that isn't set up or fails,
/// OpenStreetMap Nominatim directly. Nominatim gets its own [Dio], without the auth
/// interceptor, so the customer's token is never sent to OpenStreetMap.
class GeocodingRemoteDataSource {
  final Dio _dio;

  /// The app's API client (with the auth interceptor), for #122. Null = OpenStreetMap only.
  final Dio? _api;

  const GeocodingRemoteDataSource(this._dio, {Dio? api}) : _api = api;

  /// A Dio for Nominatim: short timeouts (the form works without it) and, off the web,
  /// the identifying User-Agent their policy asks for. Browsers forbid setting that
  /// header and send the page's Referer instead, which the policy also accepts.
  static Dio createDio() => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {
        if (!kIsWeb)
          'User-Agent':
              '${AppConstants.mapUserAgentPackage} (Garuda customer app)',
      },
    ),
  );

  /// The address at a point, or `null` when there is nothing there (e.g. the sea).
  Future<PlaceAddressModel?> reverse({
    required double latitude,
    required double longitude,
  }) async {
    final api = _api;
    if (api != null) {
      try {
        final res = await api.get<Map<String, dynamic>>(
          ApiEndpoints.geocode,
          queryParameters: {
            'lat': latitude.toStringAsFixed(6),
            'lng': longitude.toStringAsFixed(6),
          },
        );
        final data = res.data?['data'];
        if (data is Map<String, dynamic>) return PlaceAddressModel.fromApi(data);
        if (res.data?['success'] == true) return null; // Google: nothing there
      } catch (_) {
        // Not set up on the server (503 not_configured), Google down, offline: OSM below.
      }
    }
    return _reverseOsm(latitude: latitude, longitude: longitude);
  }

  Future<PlaceAddressModel?> _reverseOsm({
    required double latitude,
    required double longitude,
  }) => apiCall(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      AppConstants.reverseGeocodeUrl,
      queryParameters: {
        'format': 'jsonv2',
        'lat': latitude.toStringAsFixed(6),
        'lon': longitude.toStringAsFixed(6),
        'zoom': 18,
        'addressdetails': 1,
        'accept-language': 'en',
      },
    );
    final body = response.data;
    if (body == null || body['error'] != null || body['address'] == null) {
      return null;
    }
    return PlaceAddressModel.fromNominatim(body);
  });
}
