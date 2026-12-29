import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/menu/presentation/providers/menu_provider.dart';

void main() {
  test('the Veg tab offers veg and vegan, Non-Veg offers non-veg and egg', () {
    expect(foodTypesFor(veg: true), ['veg', 'vegan']);
    expect(foodTypesFor(veg: false), ['non_veg', 'egg']);
  });

  test('dish price is whole rupees, 1 to 9999', () {
    expect(validateDishPrice('120'), isNull);
    expect(validateDishPrice(' 9999 '), isNull);
    expect(validateDishPrice(''), 'Required');
    expect(validateDishPrice('0'), 'Price must be more than 0');
    for (final bad in ['12345', '99.5', '12a', '-5', '1,0', '₹10']) {
      expect(
        validateDishPrice(bad),
        'Whole rupees only, up to 4 digits',
        reason: bad,
      );
    }
  });
}
