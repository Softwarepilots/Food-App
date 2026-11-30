import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/restaurant/data/datasources/restaurant_remote_datasource.dart';
import 'package:garuda_partner/features/restaurant/data/models/business_hours_model.dart';

/// Answers every request with one canned response and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

RestaurantRemoteDataSource _datasource(_FakeAdapter adapter) =>
    RestaurantRemoteDataSource(Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = adapter);

const _restaurant = {
  'id': 'r-1',
  'name': 'Spice Garden',
  'cover_image_url': null,
  'address_line': '4 Market St',
  'city': 'Karaikal',
  'average_rating': '0.00',
  'total_reviews': 0,
  'is_active': true,
  'is_accepting_orders': false,
  'approval_status': 'pending',
  'display_status': 'pending',
};

void main() {
  test('createRestaurant posts the setup form and parses a pending restaurant', () async {
    final adapter = _FakeAdapter(201, {'success': true, 'data': _restaurant});

    final r = await _datasource(adapter).createRestaurant(
      name: ' Spice Garden ',
      description: '',
      addressLine: '4 Market St',
      city: 'Karaikal',
      latitude: 10.9254,
      longitude: 79.838,
      panNumber: 'abcde1234f',
      fssaiNumber: '12345678901234',
      shopLicenseNumber: 'KKL/2024/118',
      gstNumber: '',
    );

    final sent = adapter.requests.single;
    expect(sent.method, 'POST');
    expect(sent.path, '/restaurants/');
    expect(sent.data, {
      'name': 'Spice Garden',
      'description': null,
      'address_line': '4 Market St',
      'city': 'Karaikal',
      'latitude': 10.9254,
      'longitude': 79.838,
      'pan_number': 'ABCDE1234F',
      'fssai_number': '12345678901234',
      'shop_license_number': 'KKL/2024/118',
      'gst_number': null,
    });
    expect(r.isApproved, isFalse);
    expect(r.isAcceptingOrders, isFalse);
    expect(r.coverImageUrl, '');
  });

  test('second restaurant comes back as a 409 conflict', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {'code': 'conflict', 'message': 'You already have a restaurant registered.', 'details': {}},
    });

    await expectLater(
      _datasource(adapter).createRestaurant(
        name: 'A',
        description: '',
        addressLine: 'x',
        city: 'y',
        latitude: 1,
        longitude: 1,
        panNumber: 'ABCDE1234F',
        fssaiNumber: '12345678901234',
        shopLicenseNumber: 'S',
      ),
      throwsA(isA<ServerException>()
          .having((e) => e.code, 'code', 'conflict')
          .having((e) => e.message, 'message', 'You already have a restaurant registered.')),
    );
  });

  test('getMyRestaurants returns [] for a new owner and the restaurant otherwise', () async {
    expect(await _datasource(_FakeAdapter(200, {'success': true, 'data': []})).getMyRestaurants(), isEmpty);

    final adapter = _FakeAdapter(200, {'success': true, 'data': [_restaurant]});
    final mine = await _datasource(adapter).getMyRestaurants();
    expect(adapter.requests.single.path, '/restaurants/mine/');
    expect(mine.single.name, 'Spice Garden');
  });

  test('updateStatus patches only is_accepting_orders and parses the result', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {..._restaurant, 'approval_status': 'approved', 'is_accepting_orders': true},
    });

    final r = await _datasource(adapter).updateStatus(restaurantId: 'r-1', isAcceptingOrders: true);

    final sent = adapter.requests.single;
    expect(sent.method, 'PATCH');
    expect(sent.path, '/restaurants/r-1/status/');
    expect(sent.data, {'is_accepting_orders': true});
    expect(r.isAcceptingOrders, isTrue);
  });

  test('getBusinessHours parses rows and drops the seconds', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [
        {'day_of_week': 0, 'opening_time': '18:00:00', 'closing_time': '02:00:00', 'is_closed': false},
      ],
    });

    final hours = await _datasource(adapter).getBusinessHours('r-1');

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/restaurants/r-1/business-hours/');
    expect(hours.single, const BusinessHoursEntry(dayOfWeek: 0, openingTime: '18:00', closingTime: '02:00', isClosed: false));
  });

  test('updateBusinessHours PUTs the whole week as entries', () async {
    final week = [
      for (var d = 0; d < 7; d++)
        BusinessHoursEntry(dayOfWeek: d, openingTime: '09:00', closingTime: '22:00', isClosed: d == 6),
    ];
    final adapter = _FakeAdapter(200, {'success': true, 'data': [for (final e in week) e.toJson()]});

    final saved = await _datasource(adapter).updateBusinessHours('r-1', week);

    final sent = adapter.requests.single;
    expect(sent.method, 'PUT');
    expect(sent.path, '/restaurants/r-1/business-hours/');
    final entries = (sent.data as Map)['entries'] as List;
    expect(entries, hasLength(7));
    expect(entries.first, {'day_of_week': 0, 'opening_time': '09:00:00', 'closing_time': '22:00:00', 'is_closed': false});
    expect(saved, week);
  });

  test('updateStatus before approval surfaces the 409 message', () async {
    const msg = 'Your restaurant can accept orders once an admin approves it.';
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {'code': 'conflict', 'message': msg, 'details': {}},
    });

    await expectLater(
      _datasource(adapter).updateStatus(restaurantId: 'r-1', isAcceptingOrders: true),
      throwsA(isA<ServerException>().having((e) => e.code, 'code', 'conflict').having((e) => e.message, 'message', msg)),
    );
  });
}
