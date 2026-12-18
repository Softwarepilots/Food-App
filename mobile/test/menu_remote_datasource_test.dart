import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/menu/data/datasources/menu_remote_datasource.dart';

/// Answers every request with one canned response and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

MenuRemoteDataSource _datasource(_FakeAdapter adapter) => MenuRemoteDataSource(
  Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = adapter,
);

Map<String, dynamic> _food(String id, String name, {bool orderable = true}) => {
  'id': id,
  'category': 'mc-1',
  'name': name,
  'description': null,
  'image_url': null,
  'primary_image_url': null,
  'food_type': 'veg',
  'base_price': '120.00',
  'gst_rate': '5.00',
  'pricing': {
    'unit_price': '120.00',
    'discount_amount': '20.00',
    'price_after_discount': '100.00',
    'gst_rate': '5.00',
    'gst_amount': '5.00',
    'final_price': '105.00',
  },
  'is_available': orderable,
  'is_in_stock': true,
  'is_bestseller': false,
  'is_orderable': orderable,
  'calories': null,
  'preparation_time_minutes': null,
  'average_rating': '0.00',
  'total_reviews': 0,
  'variants': [
    {
      'id': 'v-1',
      'name': 'Regular',
      'price': '120.00',
      'is_default': true,
      'is_available': true,
      'is_in_stock': true,
      'is_orderable': orderable,
    },
  ],
  'addons': [
    {
      'id': 'a-1',
      'name': 'Chutney',
      'price': '15.00',
      'is_available': true,
      'max_quantity': 3,
    },
  ],
};

void main() {
  test(
    'getRestaurantMenu reads categories, server pricing, variants and add-ons',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {
          'restaurant_id': 'r-1',
          'categories': [
            {
              'id': 'mc-1',
              'name': 'Dosa',
              'sort_order': 0,
              'foods': [_food('f-1', 'Masala Dosa')],
            },
          ],
          'uncategorized': [_food('f-2', 'Chicken 65', orderable: false)],
        },
      });

      final menu = await _datasource(adapter).getRestaurantMenu('r-1');

      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.path, '/menu/restaurants/r-1/menu/');
      final dosa = menu.categories.single.foods.single;
      expect(dosa.pricing.finalPrice, 105.0);
      expect(dosa.variants.single.isDefault, isTrue);
      expect(dosa.addons.single.maxQuantity, 3);
      expect(menu.uncategorized.single.isOrderable, isFalse);
    },
  );

  test('an unlisted restaurant comes back as 404', () async {
    final adapter = _FakeAdapter(404, {
      'success': false,
      'error': {
        'code': 'not_found',
        'message': 'Restaurant not found.',
        'details': {},
      },
    });

    await expectLater(
      _datasource(adapter).getRestaurantMenu('r-9'),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'status', 404),
      ),
    );
  });

  test('getFoodReviews reads the dish reviews', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [
        {
          'id': 'fr-1',
          'user_name': 'Arun',
          'rating': 5,
          'comment': 'Crispy!',
          'created_at': '2026-11-29T10:00:00Z',
        },
      ],
      'meta': {'count': 1, 'next': null, 'previous': null},
    });

    final reviews = await _datasource(adapter).getFoodReviews('f-1');

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/menu/foods/f-1/reviews/');
    expect(reviews.single.userName, 'Arun');
    expect(reviews.single.rating, 5);
    expect(reviews.single.comment, 'Crispy!');
  });
}
