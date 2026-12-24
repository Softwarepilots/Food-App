import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/orders/data/datasources/order_remote_datasource.dart';
import 'package:foodapp_customer/features/orders/data/models/order_model.dart';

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

OrderRemoteDataSource _datasource(_FakeAdapter adapter) =>
    OrderRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

const _items = [
  {'food_id': 'f-1', 'quantity': 1, 'addon_quantities': <String, int>{}},
];

/// The contract's worked example: ₹300 food, ₹20 packing, ₹30 restaurant offer,
/// 2 km (₹25 slab incl. 18% GST), 5% food GST -> total ₹329.50, payable ₹330.
const Map<String, dynamic> billJson = {
  'distance_km': '2.0',
  'item_total': '300.00',
  'packing_charge': '20.00',
  'restaurant_discount': '30.00',
  'food_taxable': '290.00',
  'food_gst': '14.50',
  'food_cgst': '7.25',
  'food_sgst': '7.25',
  'food_gst_percent': '5.00',
  'delivery_fee_total': '25.00',
  'delivery_fee': '21.19',
  'delivery_gst': '3.81',
  'delivery_cgst': '1.90',
  'delivery_sgst': '1.91',
  'service_gst_percent': '18.00',
  'platform_discount': '0.00',
  'coupon_code': 'SPICE10',
  'total': '329.50',
  'round_off': '0.50',
  'payable': '330.00',
};

Map<String, dynamic> _orderJson({Map<String, dynamic>? bill}) => {
  'id': 'o-1',
  'order_number': 'GRD-1',
  'restaurant_id': 'r-1',
  'restaurant_name': 'Spice Garden',
  'items': const [],
  'status': 'placed',
  'payment_status': 'pending',
  'payment_method': 'cod',
  'subtotal': '300.00',
  'packing_charge': '20.00',
  'delivery_fee': '21.19',
  'tax_amount': '18.31',
  'discount_amount': '30.00',
  'round_off': '0.50',
  'total_amount': '330.00',
  'bill': bill,
  // A customer never gets these filled; the app ignores them either way.
  'restaurant_payout': null,
  'rider_pay': null,
  'created_at': '2026-12-24T10:00:00Z',
};

void main() {
  test(
    'quoteOrder posts #24 minus payment fields and parses the Bill',
    () async {
      final adapter = _FakeAdapter(200, {'success': true, 'data': billJson});

      final bill = await _datasource(adapter).quoteOrder(
        restaurantId: 'r-1',
        addressId: 'ad-1',
        items: _items,
        couponCode: 'SPICE10',
      );

      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/orders/quote/');
      expect(req.data, {
        'restaurant_id': 'r-1',
        'address_id': 'ad-1',
        'coupon_code': 'SPICE10',
        'items': _items,
      });
      expect(bill.distanceKm, 2.0);
      expect(bill.packingCharge, 20);
      expect(bill.restaurantDiscount, 30);
      expect(bill.deliveryFeeTotal, 25);
      expect(bill.totalGst, closeTo(18.31, 1e-9));
      expect(bill.roundOff, 0.5);
      expect(bill.payable, 330);
      expect(bill.payableString, '330.00');
      expect(bill.couponCode, 'SPICE10');
    },
  );

  test(
    "a refused quote keeps the server's reason in the field errors",
    () async {
      final adapter = _FakeAdapter(400, {
        'success': false,
        'error': {
          'code': 'validation_error',
          'message': 'Please check the highlighted fields.',
          'details': {
            'items': ['Minimum order is ₹149. Add ₹29 more.'],
          },
        },
      });

      await expectLater(
        _datasource(
          adapter,
        ).quoteOrder(restaurantId: 'r-1', addressId: 'ad-1', items: _items),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.fieldErrors['items'],
            'items',
            ['Minimum order is ₹149. Add ₹29 more.'],
          ),
        ),
      );
      expect(adapter.requests.single.data, isNot(contains('coupon_code')));
    },
  );

  test(
    'createOrder sends expected_payable; 409 price_changed surfaces its code',
    () async {
      final adapter = _FakeAdapter(409, {
        'success': false,
        'error': {
          'code': 'price_changed',
          'message': 'The price has changed. Please check the new bill.',
        },
      });

      await expectLater(
        _datasource(adapter).createOrder(
          restaurantId: 'r-1',
          addressId: 'ad-1',
          paymentMethod: 'cod',
          items: _items,
          expectedPayable: '330.00',
        ),
        throwsA(
          isA<ServerException>()
              .having((e) => e.code, 'code', 'price_changed')
              .having((e) => e.statusCode, 'statusCode', 409),
        ),
      );
      expect(
        (adapter.requests.single.data as Map)['expected_payable'],
        '330.00',
      );
    },
  );

  test('Order parses bill, packing_charge and round_off', () {
    final order = OrderModel.fromJson(_orderJson(bill: billJson));

    expect(order.packingCharge, 20);
    expect(order.roundOff, 0.5);
    expect(order.bill, isNotNull);
    expect(order.bill!.payable, order.totalAmount);
  });

  test('an order placed before slab pricing has no bill', () {
    final json = _orderJson()
      ..remove('bill')
      ..remove('packing_charge')
      ..remove('round_off');

    final order = OrderModel.fromJson(json);

    expect(order.bill, isNull);
    expect(order.packingCharge, 0);
    expect(order.roundOff, 0);
  });
}
