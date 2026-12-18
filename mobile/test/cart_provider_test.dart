import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/constants/app_constants.dart';
import 'package:foodapp_customer/features/cart/data/models/cart_item_model.dart';
import 'package:foodapp_customer/features/cart/presentation/providers/cart_provider.dart';
import 'package:foodapp_customer/features/menu/data/models/food_model.dart';

CartItemModel _dosa(int quantity) => CartItemModel(
  restaurantId: 'r-1',
  restaurantName: 'Spice Garden',
  food: FoodModel.fromJson({
    'id': 'f-1',
    'name': 'Masala Dosa',
    'base_price': '120.00',
  }),
  quantity: quantity,
);

void main() {
  test('the Cart + never goes past the per-line cap (N17)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final cart = container.read(cartProvider.notifier)..addItem(_dosa(19));
    final lineId = container.read(cartProvider).items.single.lineId;

    cart.updateQuantity(lineId, 20);
    expect(container.read(cartProvider).items.single.quantity, 20);
    cart.updateQuantity(lineId, 21);
    expect(
      container.read(cartProvider).items.single.quantity,
      AppConstants.maxItemQuantity,
    );

    cart.updateQuantity(lineId, 0); // − at 1 still removes the line
    expect(container.read(cartProvider).items, isEmpty);
  });

  test('adding the same dish again merges, capped at 20', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(cartProvider.notifier)
      ..addItem(_dosa(15))
      ..addItem(_dosa(10));

    final line = container.read(cartProvider).items.single;
    expect(line.quantity, AppConstants.maxItemQuantity);
  });
}
