import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/order_message_model.dart';
import '../models/order_model.dart';
import '../models/tracking_model.dart';

/// Rider orders: #40-#43, plus live tracking #70 and #71.
class DeliveryOrderRemoteDataSource {
  DeliveryOrderRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  /// The last #42 reply; null when nothing is saved. (#40 is never saved: open jobs go
  /// within seconds, and a saved one could pop up as a New Order Request.)
  PaginatedResult<OrderModel>? cachedMyDeliveries() =>
      _cache.read(ApiEndpoints.myDeliveries, _page);

  /// #40 GET /delivery/orders/available/ → `ready_for_pickup` orders no rider has claimed,
  /// oldest first, without customer details. Offline or unverified riders get a 403.
  // ponytail: one page of 100 (the API max); page through if the board ever gets that long.
  /// With the Pilot's GPS ([lat]/[lng]) the server lists only nearby restaurants' orders,
  /// nearest first (0017); without it, every ready order.
  Future<PaginatedResult<OrderModel>> getAvailableOrders({
    double? lat,
    double? lng,
  }) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.availableOrders,
      queryParameters: {'page_size': 100, 'lat': ?lat, 'lng': ?lng},
    );
    return _page(res.data!);
  });

  /// #42 GET /delivery/orders/mine/ → the rider's own deliveries, newest first. [status]
  /// is not a server filter: the Active/History tabs split the list on the phone.
  // ponytail: one page of 100 (the API max); page through when a rider's history passes that.
  Future<PaginatedResult<OrderModel>> getMyDeliveries({String? status}) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.myDeliveries,
          queryParameters: {'page_size': 100},
        );
        _cache.write(ApiEndpoints.myDeliveries, res.data);
        return _page(res.data!);
      });

  /// #41 POST /delivery/orders/{id}/accept/ → the claimed order, still `ready_for_pickup`
  /// until the pickup code (#125), with the customer's name. Someone else took it first → 409.
  Future<OrderModel> acceptOrder(String orderId) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.acceptOrder(orderId),
    );
    return OrderModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #127 POST /delivery/orders/{id}/decline/ → the server no longer lists the order on #40
  /// for this Pilot, nor alerts them about it. 404 = it's gone already (taken or cancelled).
  Future<void> declineOrder(String orderId) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(ApiEndpoints.declineOrder(orderId));
  });

  /// #124 POST /delivery/orders/{id}/arrived/ `{latitude, longitude}` → the order with
  /// `rider_arrived_at` set (repeat taps are harmless). The point must be near the restaurant,
  /// else 409 `too_far` ("You're 1.2 km from the restaurant..."). Already picked up or
  /// cancelled → 409.
  Future<OrderModel> markArrived(
    String orderId, {
    required double latitude,
    required double longitude,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.arrivedAtRestaurant(orderId),
      data: {'latitude': latitude, 'longitude': longitude},
    );
    return OrderModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #125 POST /delivery/orders/{id}/pickup/ `{code}` → the order, now `out_for_delivery`.
  /// Wrong code → 400 with `details.code`; five wrong codes → 429 for 15 minutes.
  Future<OrderModel> pickUp(String orderId, String code) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.pickUpOrder(orderId),
      data: {'code': code},
    );
    return OrderModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #43 POST /delivery/orders/{id}/deliver/ `{latitude, longitude}` → the delivered order
  /// (COD becomes paid). The point must be near the customer's pin, else 409 `too_far`. Not
  /// out for delivery any more (e.g. cancelled by an admin) → 409.
  Future<OrderModel> markDelivered(
    String orderId, {
    required double latitude,
    required double longitude,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.deliverOrder(orderId),
      data: {'latitude': latitude, 'longitude': longitude},
    );
    return OrderModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #70 PUT /delivery/partners/me/location/ → shares the rider's latest point with the
  /// customer. No delivery in progress (finished, or cancelled by an admin) → 409.
  Future<void> shareLocation({
    required double latitude,
    required double longitude,
    double? heading,
  }) => apiCall(() async {
    await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.myLocation,
      data: {
        // numeric(9,6) in the DB: 6 decimals is ~10 cm, more is noise.
        'latitude': latitude.toStringAsFixed(6),
        'longitude': longitude.toStringAsFixed(6),
        // Devices report -1 (or nothing) when the heading is unknown.
        if (heading != null && heading >= 0 && heading < 360)
          'heading': heading.toStringAsFixed(2),
      },
    );
  });

  /// #71 GET /orders/{id}/tracking/ → the map pins. Only the assigned rider (else 404).
  Future<OrderTrackingModel> getTracking(String orderId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.orderTracking(orderId),
    );
    return OrderTrackingModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });

  /// #75 GET /orders/{id}/messages/ → the chat with the customer, oldest first. With [after]
  /// (the last message id already shown) only newer messages come back. Only the assigned rider.
  Future<OrderChatModel> getChat(String orderId, {String? after}) => apiCall(
    () async {
      final res = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.orderMessages(orderId),
        queryParameters: {'after': ?after},
      );
      return OrderChatModel.fromJson(res.data!['data'] as Map<String, dynamic>);
    },
  );

  /// #76 POST /orders/{id}/messages/ → the saved message. 409 once the order is delivered.
  Future<OrderMessageModel> sendMessage(String orderId, String body) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.orderMessages(orderId),
          data: {'body': body},
        );
        return OrderMessageModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });

  static PaginatedResult<OrderModel> _page(Map<String, dynamic> body) {
    final items = (body['data'] as List<dynamic>)
        .map((json) => OrderModel.fromJson(json as Map<String, dynamic>))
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
}
