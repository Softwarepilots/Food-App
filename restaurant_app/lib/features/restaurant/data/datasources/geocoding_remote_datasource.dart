import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_error.dart';
import '../models/place_address_model.dart';

/// Map pin → address text via OpenStreetMap Nominatim (a third party, not the Garuda API).
/// Uses its own [Dio], without the auth interceptor, so the owner's token never leaves for OSM.
class GeocodingRemoteDataSource {
  GeocodingRemoteDataSource(this._dio);

  final Dio _dio;

  /// Short timeouts (the form works without it) and, off the web, the identifying User-Agent
  /// their policy asks for. Browsers forbid that header and send the page's Referer instead.
  static Dio createDio() => Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
          headers: {if (!kIsWeb) 'User-Agent': '${AppConstants.mapUserAgentPackage} (Garuda Partner app)'},
        ),
      );

  /// The address at a point, or `null` when OpenStreetMap has nothing there (e.g. the sea).
  Future<PlaceAddressModel?> reverse({required double latitude, required double longitude}) => apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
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
        final body = res.data;
        if (body == null || body['error'] != null || body['address'] == null) return null;
        return PlaceAddressModel.fromNominatim(body);
      });
}
