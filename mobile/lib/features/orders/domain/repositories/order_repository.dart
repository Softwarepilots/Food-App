import '../../../../core/network/api_response.dart';
import '../../data/models/bill_model.dart';
import '../../data/models/order_message_model.dart';
import '../../data/models/order_model.dart';
import '../../data/models/order_tracking_model.dart';

abstract class OrderRepository {
  Future<OrderModel> createOrder({
    required String restaurantId,
    required String addressId,
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    String? notes,
    String? idempotencyKey,
    String? couponCode,
    String? expectedPayable,
  });

  Future<BillModel> quoteOrder({
    required String restaurantId,
    required String addressId,
    required List<Map<String, dynamic>> items,
    String? couponCode,
  });

  Future<PaginatedResult<OrderModel>> getOrders({int page = 1});

  /// The last saved first page of My Orders; null when nothing is saved.
  PaginatedResult<OrderModel>? cachedOrders();

  Future<OrderModel> getOrderDetail(String id);

  Future<OrderTrackingModel> getTracking(String id);

  Future<OrderChatModel> getChat(String id, {String? after});

  Future<OrderMessageModel> sendMessage(String id, String body);

  Future<OrderModel> cancelOrder(String id, {String? reason});

  Future<void> submitReview(
    String orderId, {
    required int rating,
    String? comment,
    int? deliveryRating,
  });
}
