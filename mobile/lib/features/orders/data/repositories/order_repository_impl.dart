import '../../../../core/network/api_response.dart';
import '../../domain/repositories/order_repository.dart';
import '../datasources/order_remote_datasource.dart';
import '../models/bill_model.dart';
import '../models/order_message_model.dart';
import '../models/order_model.dart';
import '../models/order_tracking_model.dart';

class OrderRepositoryImpl implements OrderRepository {
  final OrderRemoteDataSource _remoteDataSource;

  OrderRepositoryImpl(this._remoteDataSource);

  @override
  Future<OrderModel> createOrder({
    required String restaurantId,
    required String addressId,
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    String? notes,
    String? idempotencyKey,
    String? couponCode,
    String? expectedPayable,
  }) {
    return _remoteDataSource.createOrder(
      restaurantId: restaurantId,
      addressId: addressId,
      items: items,
      paymentMethod: paymentMethod,
      notes: notes,
      idempotencyKey: idempotencyKey,
      couponCode: couponCode,
      expectedPayable: expectedPayable,
    );
  }

  @override
  Future<BillModel> quoteOrder({
    required String restaurantId,
    required String addressId,
    required List<Map<String, dynamic>> items,
    String? couponCode,
  }) {
    return _remoteDataSource.quoteOrder(
      restaurantId: restaurantId,
      addressId: addressId,
      items: items,
      couponCode: couponCode,
    );
  }

  @override
  Future<PaginatedResult<OrderModel>> getOrders({int page = 1}) =>
      _remoteDataSource.getOrders(page: page);

  @override
  PaginatedResult<OrderModel>? cachedOrders() =>
      _remoteDataSource.cachedOrders();

  @override
  Future<OrderModel> getOrderDetail(String id) =>
      _remoteDataSource.getOrderDetail(id);

  @override
  Future<OrderTrackingModel> getTracking(String id) =>
      _remoteDataSource.getTracking(id);

  @override
  Future<OrderChatModel> getChat(String id, {String? after}) =>
      _remoteDataSource.getChat(id, after: after);

  @override
  Future<OrderMessageModel> sendMessage(String id, String body) =>
      _remoteDataSource.sendMessage(id, body);

  @override
  Future<OrderModel> cancelOrder(String id, {String? reason}) =>
      _remoteDataSource.cancelOrder(id, reason: reason);

  @override
  Future<void> submitReview(
    String orderId, {
    required int rating,
    String? comment,
    int? deliveryRating,
  }) {
    return _remoteDataSource.submitReview(
      orderId,
      rating: rating,
      comment: comment,
      deliveryRating: deliveryRating,
    );
  }
}
