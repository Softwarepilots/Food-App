import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/features/checkout/data/models/coupon_model.dart';
import 'package:foodapp_customer/features/home/data/models/banner_model.dart';

void main() {
  test('#121 offer carries its restaurant; a platform coupon has none', () {
    final offer = CouponModel.fromJson({
      'id': 'c1',
      'code': 'SPICE10',
      'discount_type': 'flat',
      'discount_value': '10.00',
      'min_order_value': '0.00',
      'restaurant_id': 'r1',
      'restaurant': {'id': 'r1', 'name': 'Spice Garden', 'image_url': 'https://x/y.jpg'},
    });
    expect(offer.restaurantName, 'Spice Garden');
    expect(offer.restaurantImageUrl, 'https://x/y.jpg');
    expect(offer.discountLabel, '₹10 off');

    final platform = CouponModel.fromJson({
      'id': 'c2',
      'code': 'WELCOME',
      'discount_type': 'percentage',
      'discount_value': 50,
      'min_order_value': 199,
      'restaurant_id': null,
      'restaurant': null,
    });
    expect(platform.restaurantName, isNull);
    expect(platform.isRestaurantOffer, isFalse);
  });

  test('banner link (migration 0014); old banners have none', () {
    final linked = BannerModel.fromJson({
      'id': 'b1',
      'title': 'Biryani week',
      'link_type': 'category',
      'link_value': 'biryani',
    });
    expect((linked.hasLink, linked.linkType, linked.linkValue), (true, 'category', 'biryani'));
    expect(BannerModel.fromJson({'id': 'b2', 'title': 'Hello'}).hasLink, isFalse);
  });
}
