import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/checkout/data/datasources/coupon_remote_datasource.dart';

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

CouponRemoteDataSource _datasource(_FakeAdapter adapter) =>
    CouponRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

Map<String, dynamic> _coupon({String code = 'SPICE20', String? restaurantId}) =>
    {
      'id': 'c-$code',
      'code': code,
      'description': '20% off biryani',
      'discount_type': 'percentage',
      'discount_value': '20.00',
      'max_discount_amount': '100.00',
      'min_order_value': '300.00',
      'usage_limit': null,
      'times_used': 4,
      'valid_from': null,
      'valid_until': null,
      'is_active': true,
      'created_at': '2026-12-20T10:00:00Z',
      'restaurant_id': restaurantId,
    };

void main() {
  test(
    'getCoupons calls #53 with restaurant_id and parses both kinds',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': [_coupon(code: 'GARUDA50'), _coupon(restaurantId: 'r-1')],
      });

      final coupons = await _datasource(
        adapter,
      ).getCoupons(restaurantId: 'r-1');

      final req = adapter.requests.single;
      expect(req.method, 'GET');
      expect(req.path, '/coupons/');
      expect(req.queryParameters, {'restaurant_id': 'r-1'});
      expect(coupons.map((c) => c.code), ['GARUDA50', 'SPICE20']);
      expect(coupons.first.isRestaurantOffer, isFalse);
      expect(coupons.last.isRestaurantOffer, isTrue);
      expect(coupons.last.minOrderValue, 300);
      expect(coupons.last.maxDiscountAmount, 100);
    },
  );

  test('getCoupons without a restaurant sends no query', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': []});

    expect(await _datasource(adapter).getCoupons(), isEmpty);
    expect(adapter.requests.single.queryParameters, isEmpty);
  });

  test(
    'validate posts code, string subtotal and restaurant_id to #54',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {
          'coupon': _coupon(restaurantId: 'r-1'),
          'discount_amount': '84.00',
        },
      });

      final result = await _datasource(
        adapter,
      ).validate(code: 'SPICE20', subtotal: 420, restaurantId: 'r-1');

      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/coupons/validate/');
      expect(req.data, {
        'code': 'SPICE20',
        'subtotal': '420.00',
        'restaurant_id': 'r-1',
      });
      expect(result.coupon.code, 'SPICE20');
      expect(result.discountAmount, 84);
    },
  );

  test(
    "validate surfaces the server's refusal as a ValidationException",
    () async {
      const msg = "This coupon isn't valid for this restaurant.";
      final adapter = _FakeAdapter(400, {
        'success': false,
        'error': {
          'code': 'validation_error',
          'message': msg,
          'details': {
            'code': [msg],
          },
        },
      });

      expect(
        _datasource(adapter).validate(code: 'SPICE20', subtotal: 420),
        throwsA(
          isA<ValidationException>()
              .having((e) => e.message, 'message', msg)
              .having((e) => e.fieldErrors['code'], 'details.code', [msg]),
        ),
      );
    },
  );
}
