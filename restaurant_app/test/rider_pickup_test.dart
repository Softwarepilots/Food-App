import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/orders/data/models/order_model.dart';

void main() {
  Map<String, dynamic> order(String status, {String? rider, String? code}) => {
    'id': 'o1',
    'order_number': 'GRD-1',
    'status': status,
    'total_amount': '100.00',
    'delivery_partner_name': rider,
    'delivery_partner_phone': rider == null ? null : '+919800000000',
    'pickup_code': code,
  };

  test('a packed order with a Pilot shows the rider and the pickup code', () {
    final waiting = OrderModel.fromJson(
      order('ready_for_pickup', rider: 'Salahudeen', code: '0427'),
    );
    expect(waiting.awaitingRiderPickup, isTrue);
    expect(waiting.riderLabel, 'Salahudeen');
    expect(waiting.pickupCode, '0427');
    expect(waiting.riderArrivedAt, isNull);
  });

  test('no Pilot yet, or already picked up: no pickup card', () {
    expect(
      OrderModel.fromJson(order('ready_for_pickup')).awaitingRiderPickup,
      isFalse,
    );
    expect(
      OrderModel.fromJson(
        order('out_for_delivery', rider: 'Salahudeen'),
      ).awaitingRiderPickup,
      isFalse,
    );
    expect(
      OrderModel.fromJson(order('ready_for_pickup', rider: ' ')).riderLabel,
      'Your Garuda Pilot',
    );
  });
}
