import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/theme/app_theme.dart';
import 'package:foodapp_customer/features/cart/presentation/providers/cart_provider.dart';
import 'package:foodapp_customer/features/menu/data/models/food_model.dart';
import 'package:foodapp_customer/features/menu/presentation/providers/menu_provider.dart';
import 'package:foodapp_customer/features/menu/presentation/screens/food_details_screen.dart';
import 'package:foodapp_customer/features/menu/presentation/widgets/food_quick_view_sheet.dart';
import 'package:foodapp_customer/features/restaurants/data/models/restaurant_model.dart';
import 'package:foodapp_customer/features/restaurants/presentation/providers/restaurant_detail_provider.dart';
import 'package:foodapp_customer/features/restaurants/presentation/screens/restaurant_detail_screen.dart';

/// Menu cards add straight to the cart (no new screen, no message; the cart bar shows it),
/// and a menu that is all veg has no Veg / Non-Veg filter.
Map<String, dynamic> _food(String id, String name, String type) => {
  'id': id,
  'name': name,
  'base_price': '100.00',
  'food_type': type,
};

Widget _app(List<Map<String, dynamic>> foods) {
  final restaurant = RestaurantModel.fromJson({
    'id': 'r-1',
    'name': 'Spice Garden',
    'city': 'Karaikal',
    'display_status': 'open',
    'is_open_now': true,
  });
  final menu = RestaurantMenuModel.fromJson({
    'restaurant_id': 'r-1',
    'uncategorized': foods,
  });
  return ProviderScope(
    overrides: [
      restaurantDetailProvider.overrideWith(
        (ref, id) => Stream.value(restaurant),
      ),
      restaurantMenuProvider.overrideWith((ref, id) => Stream.value(menu)),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: const RestaurantDetailScreen(restaurantId: 'r-1'),
    ),
  );
}

void main() {
  testWidgets('ADD puts the dish in the cart in place and shows − qty +', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app([_food('f-1', 'Masala Dosa', 'veg')]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('ADD'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(RestaurantDetailScreen)),
    );
    expect(container.read(cartProvider).itemCount, 1);
    expect(
      find.byType(RestaurantDetailScreen),
      findsOneWidget,
    ); // no new screen
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('ADD'), findsNothing);
    expect(find.text('View Cart'), findsOneWidget);

    await tester.tap(find.byTooltip('Add one more'));
    await tester.pumpAndSettle();
    expect(container.read(cartProvider).itemCount, 2);

    await tester.tap(find.byTooltip('Remove one'));
    await tester.tap(find.byTooltip('Remove one'));
    await tester.pumpAndSettle();
    expect(container.read(cartProvider).isEmpty, isTrue);
    expect(find.text('ADD'), findsOneWidget);
  });

  testWidgets('an all-veg menu shows Pure Veg instead of the veg filter', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app([_food('f-1', 'Masala Dosa', 'veg'), _food('f-2', 'Idli', 'vegan')]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pure Veg'), findsOneWidget);
    expect(find.text('Non-Veg'), findsNothing);
  });

  testWidgets('a mixed menu keeps the Veg / Non-Veg filter', (tester) async {
    await tester.pumpWidget(
      _app([
        _food('f-1', 'Masala Dosa', 'veg'),
        _food('f-2', 'Chicken 65', 'non_veg'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pure Veg'), findsNothing);
    expect(find.text('Non-Veg'), findsOneWidget);
  });

  testWidgets('tapping a dish opens the quick view sheet, not a new page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app([
        {
          ..._food('f-1', 'Ghee Pongal', 'veg'),
          'description': 'Pure ghee and cashews',
        },
      ]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ghee Pongal'));
    await tester.pumpAndSettle();
    expect(find.byType(FoodQuickViewSheet), findsOneWidget);
    expect(find.byType(FoodDetailsScreen), findsNothing);
    expect(find.text('Pure ghee and cashews'), findsOneWidget);

    final sheet = find.byType(FoodQuickViewSheet);
    await tester.tap(find.descendant(of: sheet, matching: find.text('ADD')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RestaurantDetailScreen)),
    );
    expect(container.read(cartProvider).itemCount, 1);
    expect(
      find.descendant(of: sheet, matching: find.byTooltip('Add one more')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(FoodQuickViewSheet), findsNothing);
    expect(find.byType(RestaurantDetailScreen), findsOneWidget);
  });
}
