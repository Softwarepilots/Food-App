import '../router/route_paths.dart';

/// Where a tapped push opens in Garuda Pilot (`tab`: go to a tab instead of pushing a page):
/// Home for a new job (it shows the New Order Request while the job is still open),
/// otherwise the Notifications list.
({String path, bool tab})? pushRoute(Map<String, dynamic> data) {
  if (data['type'] == 'order_available')
    return (path: RoutePaths.home, tab: true);
  return (path: RoutePaths.notifications, tab: false);
}
