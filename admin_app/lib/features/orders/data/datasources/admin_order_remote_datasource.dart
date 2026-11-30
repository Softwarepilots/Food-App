import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/admin_order_model.dart';

class AdminOrderRemoteDataSource {
  AdminOrderRemoteDataSource(this._dio);

  final Dio _dio;

  /// #52 GET /orders/admin/all/ `?status` → every order, newest first (table columns only).
  // ponytail: one page of 100 (the API max); add paging and search when there are more orders.
  Future<PaginatedResult<AdminOrderModel>> getOrders({String? status}) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.adminOrders,
          queryParameters: {'status': ?status, 'page_size': 100},
        );
        final items = (res.data!['data'] as List<dynamic>)
            .map(
              (json) => AdminOrderModel.fromJson(json as Map<String, dynamic>),
            )
            .toList();
        final meta = res.data!['meta'] as Map<String, dynamic>?;
        return PaginatedResult(
          items: items,
          meta: ApiMeta(
            count: meta?['count'] as int? ?? items.length,
            next: meta?['next'] as String?,
            previous: meta?['previous'] as String?,
          ),
        );
      });
}
