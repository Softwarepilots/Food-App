import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/features/orders/data/models/order_model.dart';
import 'package:garuda_delivery/features/orders/data/models/tracking_model.dart';
import 'package:garuda_delivery/features/orders/presentation/widgets/navigate_sheet.dart';
import 'package:garuda_delivery/features/profile/data/models/partner_profile_model.dart';

/// The Navigate button hands off to Google Maps: the right destination, a travel mode that
/// matches the Pilot's vehicle, and only the leg of the trip the Pilot is on (pickup, then drop).
void main() {
  const point = MapPointModel(latitude: 10.925, longitude: 79.838);

  group('directionsUri', () {
    test('points Google Maps directions at the pin', () {
      final uri = directionsUri(point, VehicleType.car);
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/dir/');
      expect(uri.queryParameters['api'], '1');
      expect(uri.queryParameters['destination'], '10.925,79.838');
    });

    test('travel mode follows the vehicle', () {
      String? mode(VehicleType? v) =>
          directionsUri(point, v).queryParameters['travelmode'];
      expect(mode(VehicleType.motorcycle), 'two-wheeler');
      expect(mode(VehicleType.scooter), 'two-wheeler');
      expect(mode(VehicleType.bicycle), 'bicycling');
      expect(mode(VehicleType.car), 'driving');
      expect(mode(null), 'driving');
    });
  });

  group('only the current leg', () {
    test('the restaurant until pickup, then the customer', () {
      expect(currentLeg(null), NavigateTarget.restaurant);
      expect(currentLeg(OrderStatus.readyForPickup), NavigateTarget.restaurant);
      expect(currentLeg(OrderStatus.outForDelivery), NavigateTarget.customer);
      expect(currentLeg(OrderStatus.delivered), NavigateTarget.customer);
    });

    test('the leg picks its own pin, or none', () {
      const shop = MapPointModel(latitude: 10.92, longitude: 79.83);
      const home = MapPointModel(latitude: 10.95, longitude: 79.75);
      const t = OrderTrackingModel(
        orderId: 'o1',
        status: 'out_for_delivery',
        restaurant: shop,
        delivery: home,
      );
      expect(legPoint(t, NavigateTarget.restaurant), shop);
      expect(legPoint(t, NavigateTarget.customer), home);
      expect(
        legPoint(
          const OrderTrackingModel(
            orderId: 'o1',
            status: 'ready_for_pickup',
            restaurant: shop,
          ),
          NavigateTarget.customer,
        ),
        isNull,
      );
    });
  });
}
