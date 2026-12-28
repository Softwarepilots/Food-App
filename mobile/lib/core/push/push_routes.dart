import '../router/route_paths.dart';

/// Where a tapped push opens in the customer app (`tab`: go to a tab instead of pushing a
/// page). Every customer push is about an order.
({String path, bool tab})? pushRoute(Map<String, dynamic> data) {
  final orderId = data['order_id'];
  if (orderId is! String || orderId.isEmpty) return null;
  return (path: RoutePaths.orderDetail(orderId), tab: false);
}
