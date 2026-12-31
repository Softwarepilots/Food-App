import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../router/route_paths.dart';

/// New orders ring with the Garuda team's tone: `res/raw/garuda_order_ring.m4a` is that tone
/// three times (3 minutes), because Android plays a push sound once and can't loop it. It
/// stops when the owner opens the app (the tray is cleared) and the app rings instead.
/// Same id as `ORDER_RING` in the server's `notifications/push.py`.
const List<AndroidNotificationChannel> appPushChannels = [
  AndroidNotificationChannel(
    'garuda_order_ring',
    'New orders',
    description: 'Rings for new orders until you open the app',
    importance: Importance.max,
    sound: RawResourceAndroidNotificationSound('garuda_order_ring'),
  ),
];

/// Where a tapped push opens in Garuda Partner (`tab`: go to a tab instead of pushing a
/// page): the order for order news (new, cancelled, picked up, delivered), otherwise the
/// Notifications list (approvals, documents, welcome).
({String path, bool tab})? pushRoute(Map<String, dynamic> data) {
  final orderId = data['order_id'];
  if (orderId is String && orderId.isNotEmpty)
    return (path: RoutePaths.orderDetail(orderId), tab: false);
  return (path: RoutePaths.notifications, tab: false);
}
