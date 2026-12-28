import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/coupon_model.dart';

class CouponRemoteDataSource {
  CouponRemoteDataSource(this._dio);

  final Dio _dio;

  /// #53 GET /coupons/?restaurant_id= → active platform coupons plus [restaurantId]'s
  /// own active offers (platform coupons only when [restaurantId] is null).
  Future<List<CouponModel>> getCoupons({String? restaurantId}) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.coupons,
          queryParameters: {'restaurant_id': ?restaurantId},
        );
        return (res.data!['data'] as List<dynamic>)
            .map((json) => CouponModel.fromJson(json as Map<String, dynamic>))
            .toList();
      });

  /// #121 GET /coupons/offers/ → every live coupon for Home → Offers: platform ones
  /// first, then each listed restaurant's own (with its name and photo). Not cached:
  /// coupons change and their money must never come from an old reply.
  Future<List<CouponModel>> getOffers() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.couponOffers);
    return (res.data!['data'] as List<dynamic>)
        .map((json) => CouponModel.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  /// #54 POST /coupons/validate/ → the coupon and the discount it would give on
  /// [subtotal]. A preview only: #24 re-prices the order on the server. Sends the
  /// subtotal as a 2-decimal string so the backend's `Decimal` never sees a float.
  /// A restaurant's coupon needs its [restaurantId] or the server refuses it (400).
  Future<CouponValidationResult> validate({
    required String code,
    required double subtotal,
    String? restaurantId,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.couponValidate,
      data: {
        'code': code,
        'subtotal': subtotal.toStringAsFixed(2),
        'restaurant_id': ?restaurantId,
      },
    );
    return CouponValidationResult.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });
}
