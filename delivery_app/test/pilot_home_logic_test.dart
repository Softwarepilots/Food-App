import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/features/home/presentation/providers/auto_online_provider.dart';
import 'package:garuda_delivery/features/orders/data/models/order_model.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/new_order_alert_provider.dart';
import 'package:garuda_delivery/features/profile/data/models/partner_profile_model.dart';

OrderModel _order(String id, {DateTime? eta}) => OrderModel.fromJson({
  'id': id,
  'order_number': 'GD$id',
  'status': 'ready_for_pickup',
  'delivery_fee': '42.00',
  'estimated_delivery_at': eta?.toIso8601String(),
});

PartnerProfileModel _profile({required String status, bool verified = true}) =>
    PartnerProfileModel.fromJson({'user_id': 'u1', 'status': status, 'is_verified': verified});

void main() {
  group('NewOrderAlertNotifier', () {
    late ProviderContainer container;
    late NewOrderAlertNotifier alerts;

    setUp(() {
      container = ProviderContainer();
      alerts = container.read(newOrderAlertProvider.notifier);
    });
    tearDown(() => container.dispose());

    test('shows each new order once, one at a time', () {
      final orders = [_order('a'), _order('b')];
      expect(alerts.takeNext(orders)?.id, 'a');
      // 'a' is on screen: nothing else pops up over it.
      expect(alerts.takeNext(orders), isNull);
      alerts.closed('a');
      expect(alerts.takeNext(orders)?.id, 'b');
      alerts.closed('b');
      expect(alerts.takeNext(orders), isNull);
    });

    test('declined orders never come back', () {
      alerts.decline('a');
      expect(container.read(newOrderAlertProvider).declinedIds, {'a'});
      expect(alerts.takeNext([_order('a')]), isNull);
      expect(alerts.takeNext([_order('a'), _order('c')])?.id, 'c');
    });

    test('an order opened from the board is not popped up again', () {
      alerts.opened('a');
      alerts.closed('a');
      expect(alerts.takeNext([_order('a')]), isNull);
    });

    test('closing a different order leaves the current one showing', () {
      alerts.opened('a');
      alerts.closed('b');
      expect(container.read(newOrderAlertProvider).showingId, 'a');
    });
  });

  group('AutoOnlineNotifier.shouldGoOnline', () {
    test('only a verified, offline Pilot with the setting on', () {
      expect(AutoOnlineNotifier.shouldGoOnline(autoOnline: true, profile: _profile(status: 'offline')), isTrue);
      expect(AutoOnlineNotifier.shouldGoOnline(autoOnline: false, profile: _profile(status: 'offline')), isFalse);
      expect(
        AutoOnlineNotifier.shouldGoOnline(autoOnline: true, profile: _profile(status: 'offline', verified: false)),
        isFalse,
      );
      expect(AutoOnlineNotifier.shouldGoOnline(autoOnline: true, profile: _profile(status: 'online')), isFalse);
      expect(AutoOnlineNotifier.shouldGoOnline(autoOnline: true, profile: _profile(status: 'on_delivery')), isFalse);
      expect(AutoOnlineNotifier.shouldGoOnline(autoOnline: true, profile: null), isFalse);
    });
  });

  group('OrderModel.minutesUntilEstimatedDelivery', () {
    final now = DateTime.utc(2026, 12, 23, 12);

    test('rounds up the minutes left', () {
      final order = _order('a', eta: now.add(const Duration(minutes: 27, seconds: 10)));
      expect(order.minutesUntilEstimatedDelivery(now), 28);
    });

    test('null without an estimate or once it has passed', () {
      expect(_order('a').minutesUntilEstimatedDelivery(now), isNull);
      expect(_order('b', eta: now.subtract(const Duration(minutes: 1))).minutesUntilEstimatedDelivery(now), isNull);
    });
  });
}
