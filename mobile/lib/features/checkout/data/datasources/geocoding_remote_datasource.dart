import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_error.dart';
import '../models/place_address_model.dart';

/// Map pin → address text via OpenStreetMap Nominatim (a third-party service, not the
/// Garuda API). Takes its own [Dio], without the auth interceptor, so the customer's
/// token is never sent to OpenStreetMap.
class GeocodingRemoteDataSource {
  final Dio _dio;

  const GeocodingRemoteDataSource(this._dio);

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

  /// The address at a point, or `null` when OpenStreetMap has nothing there (e.g. the sea).
  Future<PlaceAddressModel?> reverse({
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
