import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/theme/app_theme.dart';
import 'package:garuda_delivery/features/orders/data/models/tracking_model.dart';
import 'package:garuda_delivery/features/orders/presentation/widgets/navigate_sheet.dart';
import 'package:garuda_delivery/features/profile/data/models/partner_profile_model.dart';

/// The Navigate button hands off to Google Maps: the right destination, a travel mode that
/// matches the Pilot's vehicle, and both legs of the trip (pickup and drop).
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

  Future<NavigateTarget?> pickFrom(
    WidgetTester tester, {
    required bool hasRestaurant,
    required bool hasCustomer,
    required String tap,
  }) async {
    NavigateTarget? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await showNavigateSheet(
                context,
                hasRestaurant: hasRestaurant,
                hasCustomer: hasCustomer,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(tap));
    await tester.pumpAndSettle();
    return picked;
  }

  testWidgets('offers the restaurant pickup and the customer drop', (
    tester,
  ) async {
    expect(
      await pickFrom(
        tester,
        hasRestaurant: true,
        hasCustomer: true,
        tap: 'Restaurant (pickup)',
      ),
      NavigateTarget.restaurant,
    );
    expect(
      await pickFrom(
        tester,
        hasRestaurant: true,
        hasCustomer: true,
        tap: 'Customer (drop)',
      ),
      NavigateTarget.customer,
    );
  });

  testWidgets('a leg without a map pin is disabled', (tester) async {
    final picked = await pickFrom(
      tester,
      hasRestaurant: true,
      hasCustomer: false,
      tap: 'Customer (drop)',
    );
    expect(picked, isNull);
    expect(find.text('No map pin for this address'), findsOneWidget);
  });
}
