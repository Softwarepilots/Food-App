import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/menu/data/datasources/menu_remote_datasource.dart';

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

const _dosa = {
  'id': 'f-1',
  'name': 'Masala Dosa',
  'description': null,
  'image_url': null,
  'food_type': 'veg',
  'base_price': '120.00',
  'gst_rate': '5.00',
  'is_available': true,
  'is_in_stock': true,
  'is_bestseller': true,
  'average_rating': '4.60',
  'total_reviews': 40,
  'sort_order': 0,
};

void main() {
  test('getFoods parses the owner list, prices sent as strings', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_dosa],
    });

    final foods = await _datasource(adapter).getFoods('r-1');

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/menu/restaurants/r-1/foods/');
    expect(foods.single.name, 'Masala Dosa');
    expect(foods.single.basePrice, 120.0);
    expect(foods.single.imageUrl, '');
    expect(foods.single.isAvailable, isTrue);
  });

  test(
    'setAvailability patches only is_available and parses the dish',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {..._dosa, 'is_available': false},
      });

      final food = await _datasource(
        adapter,
      ).setAvailability(restaurantId: 'r-1', foodId: 'f-1', isAvailable: false);

      final sent = adapter.requests.single;
      expect(sent.method, 'PATCH');
      expect(sent.path, '/menu/restaurants/r-1/foods/f-1/availability/');
      expect(sent.data, {'is_available': false});
      expect(food.isAvailable, isFalse);
    },
  );

  test('a dish from another restaurant comes back as 404', () async {
    final adapter = _FakeAdapter(404, {
      'success': false,
      'error': {
        'code': 'not_found',
        'message': 'Dish not found.',
        'details': {},
      },
    });

    await expectLater(
      _datasource(
        adapter,
      ).setAvailability(restaurantId: 'r-1', foodId: 'f-9', isAvailable: true),
      throwsA(isA<AppException>()),
    );
  });

  test(
    'createFood posts the form and sends an empty description as null',
    () async {
      final adapter = _FakeAdapter(201, {'success': true, 'data': _dosa});

      final food = await _datasource(adapter).createFood(
        restaurantId: 'r-1',
        name: ' Masala Dosa ',
        basePrice: 120,
        foodType: 'veg',
      );

      final sent = adapter.requests.single;
      expect(sent.method, 'POST');
      expect(sent.path, '/menu/restaurants/r-1/foods/');
      expect(sent.data, {
        'name': 'Masala Dosa',
        'base_price': 120.0,
        'food_type': 'veg',
        'description': null,
      });
      expect(food.id, 'f-1');
    },
  );

  test('price 0 comes back as a base_price field error', () async {
    final adapter = _FakeAdapter(400, {
      'success': false,
      'error': {
        'code': 'validation_error',
        'message': 'Input should be greater than 0',
        'details': {
          'base_price': ['Input should be greater than 0'],
        },
      },
    });

    await expectLater(
      _datasource(adapter).createFood(
        restaurantId: 'r-1',
        name: 'Idli',
        basePrice: 0,
        foodType: 'veg',
      ),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.fieldErrors.containsKey('base_price'),
          'has base_price',
          isTrue,
        ),
      ),
    );
  });

  test('updateFood sends a PATCH to #126 and parses the dish', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {..._dosa, 'name': 'Ghee Dosa', 'description': 'Crispy'},
    });
    final food = await _datasource(adapter).updateFood(
      restaurantId: 'r-1',
      foodId: 'f-1',
      name: ' Ghee Dosa ',
      basePrice: 140,
      foodType: 'vegan',
      description: ' Crispy ',
    );
    final sent = adapter.requests.single;
    expect(sent.method, 'PATCH');
    expect(sent.path, '/menu/restaurants/r-1/foods/f-1/');
    expect(sent.data, {
      'name': 'Ghee Dosa',
      'base_price': 140,
      'food_type': 'vegan',
      'description': 'Crispy',
    });
    expect(food.name, 'Ghee Dosa');
    expect(food.description, 'Crispy');
  });
}
