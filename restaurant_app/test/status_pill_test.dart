import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/dashboard/presentation/widgets/home_hero.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';

RestaurantModel _restaurant({
  required bool accepting,
  required String display,
}) => RestaurantModel(
  id: 'r1',
  name: 'Spice Garden',
  coverImageUrl: '',
  addressLine: 'Main Road',
  city: 'Karaikal',
  averageRating: 0,
  totalReviews: 0,
  isActive: true,
  isAcceptingOrders: accepting,
  approvalStatus: 'approved',
  displayStatus: display,
);

Future<void> _pump(WidgetTester tester, RestaurantModel r) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: StatusPill(restaurant: r, isToggling: false, onChanged: (_) {}),
    ),
  ),
);

void main() {
  testWidgets('switched on and open: Active', (tester) async {
    await _pump(tester, _restaurant(accepting: true, display: 'open'));
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('switched on but customers see Closed: Outside hours', (
    tester,
  ) async {
    await _pump(tester, _restaurant(accepting: true, display: 'closed'));
    expect(find.text('Outside hours'), findsOneWidget);
    expect(find.text('Active'), findsNothing);
  });

  testWidgets('switched off: Offline', (tester) async {
    await _pump(tester, _restaurant(accepting: false, display: 'closed'));
    expect(find.text('Offline'), findsOneWidget);
  });
}
