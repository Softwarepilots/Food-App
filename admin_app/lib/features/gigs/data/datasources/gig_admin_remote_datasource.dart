import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/gig_model.dart';

class GigAdminRemoteDataSource {
  GigAdminRemoteDataSource(this._dio);

  final Dio _dio;

  /// #70 GET /delivery/admin/shifts/ → gigs that haven't ended, soonest first.
  // ponytail: one page of 100 (the API max); page through if there are ever more.
  Future<List<GigModel>> getGigs() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.adminShifts,
      queryParameters: {'page_size': 100},
    );
    return (res.data!['data'] as List<dynamic>)
        .map((json) => GigModel.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  /// #71 POST /delivery/admin/shifts/ → the new gig. Same date + start time → 409.
  Future<GigModel> create(Map<String, dynamic> body) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.adminShifts,
      data: body,
    );
    return GigModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
