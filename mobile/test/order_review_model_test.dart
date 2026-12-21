import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/features/orders/data/models/order_model.dart';

Map<String, dynamic> _order({Object? review}) => {
  'id': 'o-1',
  'order_number': 'GRD-1',
  'restaurant_id': 'r-1',
  'restaurant_name': 'Sea Shell',
  'items': const [],
  'delivery_address_text': '12, Beach Rd',
  'status': 'delivered',
  'subtotal': '200.00',
  'delivery_fee': '30.00',
  'tax_amount': '10.00',
  'discount_amount': '0.00',
  'total_amount': '240.00',
  'created_at': '2026-12-21T10:00:00Z',
  'review': review,
};

void main() {
  test('a reviewed order carries the saved review', () {
    final o = OrderModel.fromJson(
      _order(
        review: {
          'rating': 4,
          'delivery_rating': 5,
          'comment': 'Hot',
          'updated_at': '2026-12-21T11:00:00Z',
        },
      ),
    );
    expect(
      o.review,
      const OrderReviewModel(rating: 4, deliveryRating: 5, comment: 'Hot'),
    );
  });

  test('an order without a review (null or missing) has none', () {
    expect(OrderModel.fromJson(_order()).review, isNull);
    expect(OrderModel.fromJson(_order()..remove('review')).review, isNull);
  });
}
