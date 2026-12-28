import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/providers/order_sounds.dart';
import 'package:garuda_partner/core/push/push_notifications.dart';
import 'package:garuda_partner/core/push/push_routes.dart';
import 'package:garuda_partner/core/router/route_paths.dart';

void main() {
  test('channel ids match the server (notifications/push.py)', () {
    expect(PushChannels.alert.id, 'garuda_alert');
    expect(PushChannels.cancel.id, 'garuda_cancel');
    expect(PushChannels.general.id, 'garuda_general');
    expect(PushChannels.quiet.playSound, isFalse);
  });

  test(
    'a push that arrives while the app is open plays the matching order sound',
    () {
      expect(soundForPush('order_received'), OrderSound.newOrder);
      expect(soundForPush('order_available'), OrderSound.newOrder);
      expect(soundForPush('order_accepted'), OrderSound.accepted);
      expect(soundForPush('order_cancelled'), OrderSound.cancelled);
      expect(soundForPush('order_delivered'), isNull);
      expect(soundForPush(null), isNull);
    },
  );

  test('a tapped push opens the right screen', () {
    expect(
      pushRoute({'order_id': 'o1', 'type': 'order_received'})?.path,
      RoutePaths.orderDetail('o1'),
    );
    expect(
      pushRoute({'type': 'restaurant_approved'})?.path,
      RoutePaths.notifications,
    );
  });
}
