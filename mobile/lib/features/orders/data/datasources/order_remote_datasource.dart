import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/bill_model.dart';
import '../models/order_message_model.dart';
import '../models/order_model.dart';
import '../models/order_tracking_model.dart';

/// Customer orders: #24-#28.
class OrderRemoteDataSource {
  OrderRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static PaginatedResult<OrderModel> _parseOrders(Map<String, dynamic> body) {
    final items = (body['data'] as List<dynamic>)
        .map((json) => OrderModel.fromJson(json as Map<String, dynamic>))
        .toList();
    final meta = body['meta'] as Map<String, dynamic>? ?? const {};
    return PaginatedResult(
      items: items,
      meta: ApiMeta(
        count: meta['count'] as int? ?? items.length,
        next: meta['next'] as String?,
        previous: meta['previous'] as String?,
      ),
    );
  }

  /// The last first page of #25; null when nothing is saved.
  PaginatedResult<OrderModel>? cachedOrders() =>
      _cache.read(ApiEndpoints.orders, _parseOrders);

  /// #24 POST /orders/ → the new order. Only ids and quantities are sent; the server
  /// prices everything. Resending the same [idempotencyKey] returns the first order
  /// (200) instead of placing a second one.
  /// [couponCode] is optional; the server re-checks it (incl. that a restaurant's own
  /// coupon matches this order's restaurant) and computes the discount itself.
  /// [expectedPayable] is the 2-decimal `payable` of the bill the customer saw (#107);
  /// if the server's price differs it answers 409 `price_changed` and places nothing.
  Future<OrderModel> createOrder({
    required String restaurantId,
    required String addressId,
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    String? notes,
    String? idempotencyKey,
    String? couponCode,
    String? expectedPayable,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.orders,
      data: {
        'restaurant_id': restaurantId,
        'address_id': addressId,
        'payment_method': paymentMethod,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        'idempotency_key': ?idempotencyKey,
        'coupon_code': ?couponCode,
        'expected_payable': ?expectedPayable,
        'items': items,
      },
    );
    return OrderModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #107 POST /orders/quote/ → the bill #24 would charge for this cart, address and
  /// coupon. Same body as #24 minus payment fields, and the same 400s (minimum order
  /// in `details.items`, out of area / no map pin in `details.address_id`, a bad
  /// coupon in `details.code`). Writes nothing.
  Future<BillModel> quoteOrder({
    required String restaurantId,
    required String addressId,
    required List<Map<String, dynamic>> items,
    String? couponCode,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.orderQuote,
      data: {
        'restaurant_id': restaurantId,
        'address_id': addressId,
        'coupon_code': ?couponCode,
        'items': items,
      },
    );
    return BillModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #25 GET /orders/?page=N → the caller's own orders, newest first, with item lines
  /// and the rider's name and phone once one is assigned.
  Future<PaginatedResult<OrderModel>> getOrders({int page = 1}) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.orders,
          queryParameters: {'page': page},
        );
        if (page == 1) _cache.write(ApiEndpoints.orders, res.data);
        return _parseOrders(res.data!);
      });

  /// #26 GET /orders/{id}/ → one of the caller's orders (another customer's id is a 404).
  Future<OrderModel> getOrderDetail(String id) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.order(id));
    return OrderModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #71 GET /orders/{id}/tracking/ → map pins; `rider` only while out for delivery.
  /// Another customer's order → 404.
  Future<OrderTrackingModel> getTracking(String id) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.orderTracking(id),
    );
    return OrderTrackingModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });

  /// #75 GET /orders/{id}/messages/ → the chat with the delivery partner, oldest first.
  /// With [after] (the last message id already shown) only newer messages come back.
  Future<OrderChatModel> getChat(String id, {String? after}) => apiCall(
    () async {
      final res = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.orderMessages(id),
        queryParameters: {'after': ?after},
      );
      return OrderChatModel.fromJson(res.data!['data'] as Map<String, dynamic>);
    },
  );

  /// #76 POST /orders/{id}/messages/ → the saved message. 409 once the chat is closed
  /// (no rider yet, or the order is finished).
  Future<OrderMessageModel> sendMessage(String id, String body) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.orderMessages(id),
          data: {'body': body},
        );
        return OrderMessageModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });

  /// #27 POST /orders/{id}/cancel/ → the cancelled order. Only while placed or accepted;
  /// later the server answers 409.
  Future<OrderModel> cancelOrder(String id, {String? reason}) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.cancelOrder(id),
          data: {
            if (reason != null && reason.trim().isNotEmpty)
              'reason': reason.trim(),
          },
        );
        return OrderModel.fromJson(res.data!['data'] as Map<String, dynamic>);
      });

  /// #28 POST /orders/{id}/review/ `{ rating, delivery_rating?, comment? }`. Only for a
  /// delivered order (else 409); resubmitting replaces the same review.
  Future<void> submitReview(
    String orderId, {
    required int rating,
    String? comment,
    int? deliveryRating,
  }) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.orderReview(orderId),
      data: {
        'rating': rating,
        'delivery_rating': ?deliveryRating,
        if (comment != null && comment.trim().isNotEmpty)
          'comment': comment.trim(),
      },
    );
  });
}
