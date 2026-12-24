import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/banner_model.dart';

class BannerAdminRemoteDataSource {
  BannerAdminRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static PaginatedResult<BannerModel> _parsePage(Map<String, dynamic> body) {
    final items = (body['data'] as List<dynamic>)
        .map((json) => BannerModel.fromJson(json as Map<String, dynamic>))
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

  /// The last #59 reply; null when nothing is saved.
  PaginatedResult<BannerModel>? cachedBanners() =>
      _cache.read(ApiEndpoints.adminBanners, _parsePage);

  /// #59 GET /banners/admin/all/ → every banner.
  Future<PaginatedResult<BannerModel>> getBanners() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.adminBanners);
    _cache.write(ApiEndpoints.adminBanners, res.data);
    return _parsePage(res.data!);
  });

  /// #60 POST /banners/admin/ → the new banner.
  Future<BannerModel> create(Map<String, dynamic> body) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.createBanner,
      data: body,
    );
    return BannerModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #61 PATCH /banners/admin/{id}/ → the updated banner. Only sent fields change.
  Future<BannerModel> update(String bannerId, Map<String, dynamic> body) =>
      apiCall(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          ApiEndpoints.adminBanner(bannerId),
          data: body,
        );
        return BannerModel.fromJson(res.data!['data'] as Map<String, dynamic>);
      });

  /// #62 DELETE /banners/admin/{id}/
  Future<void> delete(String bannerId) =>
      apiCall(() => _dio.delete<void>(ApiEndpoints.adminBanner(bannerId)));

  /// #65 POST /banners/admin/image/ → uploads to Supabase Storage, returns its public URL.
  Future<String> uploadImage(
    List<int> bytes,
    String filename,
    String contentType,
  ) => apiCall(() async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        bytes,
        filename: filename,
        contentType: DioMediaType.parse(contentType),
      ),
    });
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.uploadBannerImage,
      data: form,
    );
    return res.data!['data']['url'] as String;
  });
}
