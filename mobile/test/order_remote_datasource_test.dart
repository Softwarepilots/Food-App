import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/orders/data/datasources/order_remote_datasource.dart';
import 'package:foodapp_customer/features/orders/data/models/order_model.dart';
import 'package:foodapp_customer/features/orders/data/models/order_tracking_model.dart';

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

Future<OrderModel> _place(OrderRemoteDataSource ds) => ds.createOrder(
  restaurantId: 'r-1',
  addressId: 'ad-1',
  paymentMethod: 'cod',
  notes: '  ',
  idempotencyKey: 'key-1',
  items: [
    {'food_id': 'f-1', 'quantity': 2, 'addon_quantities': <String, int>{}},
  ],
);

void main() {
  test(
    'createOrder posts ids only and parses the server-priced order',
    () async {
      final adapter = _FakeAdapter(201, {
        'success': true,
        'data': {
          'id': 'o-77',
          'order_number': 'GRD-1077',
          'restaurant_id': 'r-1',
          'restaurant_name': 'Spice Garden',
          'items': [
            {
              'id': 'i-1',
              'food_name': 'Masala Dosa',
              'variant_name': null,
              'addon_names': ['Chutney'],
              'quantity': 2,
              'unit_price': '130.00',
              'line_total': '260.00',
              'notes': null,
            },
          ],
          'delivery_address_text': '12 Beach Rd, Karaikal, Puducherry 609602',
          'status': 'placed',
          'payment_status': 'pending',
          'payment_method': 'cod',
          'subtotal': '260.00',
          'delivery_fee': '30.00',
          'tax_amount': '13.00',
          'discount_amount': '0.00',
          'total_amount': '303.00',
          'created_at': '2026-11-30T10:00:00Z',
        },
      });

      final order = await _place(_datasource(adapter));

      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/orders/');
      final sent = req.data as Map<String, dynamic>;
      expect(sent['idempotency_key'], 'key-1');
      expect(sent.containsKey('notes'), isFalse); // blank note is not sent
      expect(sent.keys, isNot(contains('total_amount')));
      expect(order.orderNumber, 'GRD-1077');
      expect(order.totalAmount, 303.0);
      expect(order.items.single.addonNames, ['Chutney']);
    },
  );

  test(
    'createOrder maps a closed restaurant (409) to a ServerException',
    () async {
      final adapter = _FakeAdapter(409, {
        'success': false,
        'error': {
          'code': 'conflict',
          'message': "This restaurant isn't taking orders right now.",
        },
      });

      expect(
        _place(_datasource(adapter)),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            contains('taking orders'),
          ),
        ),
      );
    },
  );

  test("getOrders reads a page of the caller's orders", () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [
        {
          'id': 'o-2',
          'order_number': 'GRD-1002',
          'restaurant_name': 'Spice Garden',
          'status': 'preparing',
          'total_amount': '412.00',
          'created_at': '2026-11-30T10:00:00Z',
          'items': [],
        },
      ],
      'meta': {
        'count': 21,
        'next': 'http://test/api/v1/orders/?page=3',
        'previous': 'x',
      },
    });

    final result = await _datasource(adapter).getOrders(page: 2);

    expect(adapter.requests.single.path, '/orders/');
    expect(adapter.requests.single.queryParameters, {'page': 2});
    expect(result.meta.count, 21);
    expect(result.meta.hasMore, isTrue);
    expect(result.items.single.status, OrderStatus.preparing);
    expect(result.items.single.restaurantName, 'Spice Garden');
  });

  test('getOrderDetail, cancelOrder and submitReview hit #26-#28', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'id': 'o-1',
        'order_number': 'GRD-1001',
        'status': 'cancelled',
        'created_at': '2026-11-30T10:00:00Z',
      },
    });
    final ds = _datasource(adapter);

    final order = await ds.getOrderDetail('o-1');
    await ds.cancelOrder('o-1', reason: ' Ordered by mistake ');
    await ds.cancelOrder('o-1');
    await ds.submitReview('o-1', rating: 5, deliveryRating: 4, comment: '  ');

    final r = adapter.requests;
    expect(order.status, OrderStatus.cancelled);
    expect([r[0].method, r[0].path], ['GET', '/orders/o-1/']);
    expect([r[1].method, r[1].path], ['POST', '/orders/o-1/cancel/']);
    expect(r[1].data, {'reason': 'Ordered by mistake'});
    expect(r[2].data, <String, dynamic>{});
    expect(r[3].path, '/orders/o-1/review/');
    expect(r[3].data, {'rating': 5, 'delivery_rating': 4});
  });

  test(
    'cancelling after the restaurant started preparing is a ServerException',
    () async {
      final adapter = _FakeAdapter(409, {
        'success': false,
        'error': {
          'code': 'conflict',
          'message': "This order is already preparing and can't be cancelled.",
        },
      });

      expect(
        _datasource(adapter).cancelOrder('o-1'),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            contains('preparing'),
          ),
        ),
      );
    },
  );

  test(
    '#71 parses the pins; the rider pin is null until they share a point',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {
          'order_id': 'o-1',
          'status': 'ready_for_pickup',
          'restaurant': {'latitude': '10.925000', 'longitude': '79.838000'},
          'delivery': {'latitude': '10.925400', 'longitude': '79.838000'},
          'rider': null,
        },
      });

      final t = await _datasource(adapter).getTracking('o-1');

      expect(adapter.requests.single.path, '/orders/o-1/tracking/');
      expect(
        t.delivery,
        const MapPointModel(latitude: 10.9254, longitude: 79.838),
      );
      expect((t.rider, t.riderRecordedAt), (null, null));
    },
  );

  test("#71 for someone else's order (404) is a ServerException", () async {
    final adapter = _FakeAdapter(404, {
      'success': false,
      'error': {'code': 'not_found', 'message': 'Order not found.'},
    });

    expect(
      _datasource(adapter).getTracking('o-9'),
      throwsA(isA<ServerException>()),
    );
  });
}
