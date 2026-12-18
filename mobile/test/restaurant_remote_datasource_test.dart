import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/restaurants/data/datasources/restaurant_remote_datasource.dart';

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

RestaurantRemoteDataSource _datasource(_FakeAdapter adapter) =>
    RestaurantRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

const _card = {
  'id': 'r-1',
  'name': 'Spice Garden',
  'cover_image_url': null,
  'primary_image_url': 'https://x/1.jpg',
  'images': [
    {'id': 'i-1', 'image_url': 'https://x/1.jpg', 'is_primary': true},
  ],
  'cuisine_tags': ['South Indian'],
  'categories': [
    {'id': 'c-1', 'slug': 'biryani', 'name': 'Biryani', 'icon_url': null},
  ],
  'address_line': '4 Market St',
  'city': 'Karaikal',
  'avg_prep_time_minutes': 25,
  'average_rating': '4.40',
  'total_reviews': 128,
  'display_status': 'open',
  'is_open_now': true,
  'distance_km': null,
  'is_favorite': false,
};

void main() {
  test('getRestaurants sends only the filters that are set', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_card],
      'meta': {
        'count': 12,
        'next': 'http://test/api/v1/restaurants/?page=2',
        'previous': null,
      },
    });

    final page = await _datasource(
      adapter,
    ).getRestaurants(category: 'biryani', vegFilter: '', search: '  ');

    final sent = adapter.requests.single;
    expect(sent.method, 'GET');
    expect(sent.path, '/restaurants/');
    expect(sent.queryParameters, {'page': 1, 'category': 'biryani'});
    final r = page.items.single;
    expect(r.name, 'Spice Garden');
    expect(r.averageRating, 4.4);
    expect(r.categories.single.slug, 'biryani');
    expect(r.isOpenNow, isTrue);
    expect(page.meta.count, 12);
    expect(page.meta.hasMore, isTrue);
  });

  test('veg, only_open and location are sent when set', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [],
      'meta': {'count': 0},
    });

    await _datasource(
      adapter,
    ).getRestaurants(vegFilter: 'veg', onlyOpen: true, lat: 10.9, lng: 79.8);

    expect(adapter.requests.single.queryParameters, {
      'page': 1,
      'lat': 10.9,
      'lng': 79.8,
      'only_open': true,
      'veg': 'veg',
    });
  });

  test('getCategories reads the chips', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [
        {'id': 'c-1', 'slug': 'biryani', 'name': 'Biryani', 'icon_url': null},
      ],
    });

    final cats = await _datasource(adapter).getCategories();

    expect(adapter.requests.single.path, '/restaurants/categories/');
    expect(cats.single.name, 'Biryani');
  });

  test('setFavorite POSTs to save and DELETEs to unsave', () async {
    final on = _FakeAdapter(200, {
      'success': true,
      'data': {'is_favorite': true},
    });
    expect(await _datasource(on).setFavorite('r-1', true), isTrue);
    expect(on.requests.single.method, 'POST');
    expect(on.requests.single.path, '/restaurants/r-1/favorite/');

    final off = _FakeAdapter(200, {
      'success': true,
      'data': {'is_favorite': false},
    });
    expect(await _datasource(off).setFavorite('r-1', false), isFalse);
    expect(off.requests.single.method, 'DELETE');
  });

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
      _datasource(adapter).setFavorite('r-9', true),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'status', 404),
      ),
    );
  });

  test(
    'getRestaurantDetail reads the card plus hours and description',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {
          ..._card,
          'description': 'South Indian tiffin',
          'delivery_radius_km': '10.00',
          'business_hours': [
            {
              'day_of_week': 0,
              'opening_time': '09:00:00',
              'closing_time': '22:00:00',
              'is_closed': false,
            },
          ],
        },
      });

      final r = await _datasource(adapter).getRestaurantDetail('r-1');

      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.path, '/restaurants/r-1/');
      expect(r.description, 'South Indian tiffin');
      expect(r.deliveryRadiusKm, 10.0);
      expect(r.businessHours.single.dayOfWeek, 0);
    },
  );

  test('getFavorites reads the saved restaurants', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [
        {..._card, 'is_favorite': true},
      ],
      'meta': {'count': 1, 'next': null, 'previous': null},
    });

    final page = await _datasource(adapter).getFavorites();

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/restaurants/favorites/');
    expect(adapter.requests.single.queryParameters, {'page': 1});
    expect(page.items.single.isFavorite, isTrue);
    expect(page.meta.hasMore, isFalse);
  });
}
