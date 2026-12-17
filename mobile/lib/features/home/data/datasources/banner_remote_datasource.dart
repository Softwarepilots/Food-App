import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/banner_model.dart';

class BannerRemoteDataSource {
  BannerRemoteDataSource(this._dio);

  final Dio _dio;

  /// #58 GET /banners/ → active banners, in `sort_order`, for the Home screen carousel.
  Future<List<BannerModel>> getBanners() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.banners);
    return (res.data!['data'] as List<dynamic>)
        .map((json) => BannerModel.fromJson(json as Map<String, dynamic>))
        .toList();
  });
}
