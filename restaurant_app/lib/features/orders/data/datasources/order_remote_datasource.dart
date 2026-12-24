import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../../core/network/api_response.dart';
import '../models/order_model.dart';

class OrderRemoteDataSource {
  OrderRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static List<OrderModel> _parseOrders(Map<String, dynamic> body) =>
      (body['data'] as List<dynamic>)
          .map((json) => OrderModel.fromJson(json as Map<String, dynamic>))
          .toList();

  /// The last first page of #29; null when nothing is saved.
  List<OrderModel>? cachedRestaurantOrders() =>
      _cache.read(ApiEndpoints.restaurantOrders, _parseOrders);

  /// #29 GET /orders/restaurant-orders/ → the caller's restaurant's orders, newest first,
  /// with customer name and phone. [status] is not a server filter: the Active/History
  /// tabs split the list on the phone.
  // ponytail: one page of 100 (the API max) per poll; page through if a day ever passes 100 orders.
  Future<PaginatedResult<OrderModel>> getRestaurantOrders({
    int page = 1,
    String? status,
  }) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurantOrders,
      queryParameters: {'page': page, 'page_size': 100},
    );
    if (page == 1) _cache.write(ApiEndpoints.restaurantOrders, res.data);
    final items = _parseOrders(res.data!);
    final meta = res.data!['meta'] as Map<String, dynamic>? ?? const {};
    return PaginatedResult(
      items: items,
      meta: ApiMeta(
        count: meta['count'] as int? ?? items.length,
        next: meta['next'] as String?,
        previous: meta['previous'] as String?,
      ),
    );
  });

  /// #30 PATCH /orders/{id}/status/ → the updated order. Accepting needs [prepTimeMinutes]
  /// (1-180). A step that no longer fits (e.g. the customer cancelled first) is a 409.
  Future<OrderModel> updateStatus(
    String orderId,
    OrderStatus status, {
    int? prepTimeMinutes,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.orderStatus(orderId),
      data: {'status': status.apiValue, 'prep_time_minutes': ?prepTimeMinutes},
    );
    return OrderModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
