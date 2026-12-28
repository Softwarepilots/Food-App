import '../router/route_paths.dart';

/// Where a tapped push opens in Garuda Partner (`tab`: go to a tab instead of pushing a
/// page): the order for order news (new, cancelled, picked up, delivered), otherwise the
/// Notifications list (approvals, documents, welcome).
({String path, bool tab})? pushRoute(Map<String, dynamic> data) {
  final orderId = data['order_id'];
  if (orderId is String && orderId.isNotEmpty)
    return (path: RoutePaths.orderDetail(orderId), tab: false);
  return (path: RoutePaths.notifications, tab: false);
}
