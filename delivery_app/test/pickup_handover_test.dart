import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/network/api_endpoints.dart';
import 'package:garuda_delivery/features/orders/data/models/order_model.dart';

void main() {
  Map<String, dynamic> order(String status, {String? arrived}) => {
    'id': 'o1',
    'order_number': 'GRD-1',
    'status': status,
    'total_amount': '100.00',
    'rider_arrived_at': arrived,
  };

  test('an accepted order waits for pickup until the code is entered', () {
    final going = OrderModel.fromJson(order('ready_for_pickup'));
    expect(going.awaitingPickup, isTrue);
    expect(going.riderArrivedAt, isNull);
    final there = OrderModel.fromJson(
      order('ready_for_pickup', arrived: '2026-12-29T10:00:00Z'),
    );
    expect(there.riderArrivedAt, isNotNull);
    expect(
      OrderModel.fromJson(order('out_for_delivery')).awaitingPickup,
      isFalse,
    );
  });

  test('pickup endpoints (#124, #125)', () {
    expect(
      ApiEndpoints.arrivedAtRestaurant('o1'),
      '/delivery/orders/o1/arrived/',
    );
    expect(ApiEndpoints.pickUpOrder('o1'), '/delivery/orders/o1/pickup/');
  });
}
