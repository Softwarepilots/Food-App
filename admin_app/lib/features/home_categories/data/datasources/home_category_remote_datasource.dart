import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/home_category_model.dart';

class HomeCategoryRemoteDataSource {
  HomeCategoryRemoteDataSource(this._dio, {ApiCache? cache}) : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static List<HomeCategoryModel> _parseAll(Map<String, dynamic> body) => (body['data'] as List<dynamic>)
      .map((json) => HomeCategoryModel.fromJson(json as Map<String, dynamic>))
      .toList();

  /// The last #88 reply; null when nothing is saved.
  List<HomeCategoryModel>? cachedAll() => _cache.read(ApiEndpoints.homeCategories, _parseAll);

  HomeCategoryModel _one(Response<Map<String, dynamic>> res) =>
      HomeCategoryModel.fromJson(res.data!['data'] as Map<String, dynamic>);

  /// #88 GET /restaurants/admin/categories/ → every category, in display order.
  Future<List<HomeCategoryModel>> getAll() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.homeCategories);
    _cache.write(ApiEndpoints.homeCategories, res.data);
    return _parseAll(res.data!);
  });

  /// #89 POST → the new category. A name that matches an existing one gives 409.
  Future<HomeCategoryModel> create(String name, {int? sortOrder}) => apiCall(() async {
    return _one(
      await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.homeCategories,
        data: {'name': name, 'sort_order': ?sortOrder},
      ),
    );
  });

  /// #90 PATCH → rename and/or reorder. Audited.
  Future<HomeCategoryModel> update(String id, {String? name, int? sortOrder}) => apiCall(() async {
    return _one(
      await _dio.patch<Map<String, dynamic>>(
        ApiEndpoints.homeCategory(id),
        data: {'name': ?name, 'sort_order': ?sortOrder},
      ),
    );
  });

  /// #91 DELETE. Restaurant links to it go too. Audited.
  Future<void> delete(String id) => apiCall(() => _dio.delete<void>(ApiEndpoints.homeCategory(id)));

  /// #92 POST multipart `file` → the category with its new `icon_url`. Audited.
  Future<HomeCategoryModel> uploadImage(String id, List<int> bytes, String filename, String contentType) =>
      apiCall(() async {
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(bytes, filename: filename, contentType: DioMediaType.parse(contentType)),
        });
        return _one(await _dio.post<Map<String, dynamic>>(ApiEndpoints.homeCategoryImage(id), data: form));
      });
}
