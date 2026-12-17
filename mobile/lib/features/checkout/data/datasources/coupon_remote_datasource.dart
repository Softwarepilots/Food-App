import 'package:dio/dio.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_response.dart';
import '../models/coupon_model.dart';

class CouponRemoteDataSource {
  final Dio _dio;

  CouponRemoteDataSource(this._dio);

  Future<List<CouponModel>> getActiveCoupons() async {
    try {
      final response = await _dio.get(ApiConstants.coupons);
      final data = unwrapData(response) as List<dynamic>;
      return data
          .map((e) => CouponModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw mapDioExceptionToAppException(e);
    }
  }

  Future<CouponValidationResult> validateCoupon({
    required String code,
    required double subtotal,
  }) async {
    try {
      final response = await _dio.post(
        ApiConstants.couponValidate,
        data: {'code': code, 'subtotal': subtotal},
      );
      return CouponValidationResult.fromJson(
        unwrapData(response) as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw mapDioExceptionToAppException(e);
    }
  }
}
