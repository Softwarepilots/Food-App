import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../router/route_paths.dart';

/// New jobs ring with the Garuda team's 40 s ringtone (`res/raw/garuda_job_ring.m4a`), the
/// time a Pilot has to accept. Same id as `JOB_RING` in the server's `notifications/push.py`.
const List<AndroidNotificationChannel> appPushChannels = [
  AndroidNotificationChannel(
    'garuda_job_ring',
    'New jobs',
    description: 'Rings for 40 seconds when a new order is near you',
    importance: Importance.max,
    sound: RawResourceAndroidNotificationSound('garuda_job_ring'),
  ),
];

/// Where a tapped push opens in Garuda Pilot (`tab`: go to a tab instead of pushing a page):
/// Home for a new job (it shows the New Order Request while the job is still open),
/// otherwise the Notifications list.
({String path, bool tab})? pushRoute(Map<String, dynamic> data) {
  if (data['type'] == 'order_available')
    return (path: RoutePaths.home, tab: true);
  return (path: RoutePaths.notifications, tab: false);
}
