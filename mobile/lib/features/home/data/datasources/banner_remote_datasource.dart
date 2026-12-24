import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/banner_model.dart';

class BannerRemoteDataSource {
  BannerRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static List<BannerModel> _parse(Map<String, dynamic> body) =>
      (body['data'] as List<dynamic>)
          .map((json) => BannerModel.fromJson(json as Map<String, dynamic>))
          .toList();

  /// The last #58 reply; null when nothing is saved.
  List<BannerModel>? cachedBanners() =>
      _cache.read(ApiEndpoints.banners, _parse);

  /// #58 GET /banners/ → active banners, in `sort_order`, for the Home screen carousel.
  Future<List<BannerModel>> getBanners() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.banners);
    _cache.write(ApiEndpoints.banners, res.data);
    return _parse(res.data!);
  });
}
