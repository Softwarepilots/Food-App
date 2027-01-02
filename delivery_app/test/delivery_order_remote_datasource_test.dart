import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/features/orders/data/datasources/delivery_order_remote_datasource.dart';
import 'package:garuda_delivery/features/orders/data/models/order_model.dart';
import 'package:garuda_delivery/features/orders/data/models/tracking_model.dart';
import 'package:garuda_delivery/features/orders/presentation/widgets/delivery_order_card.dart';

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

DeliveryOrderRemoteDataSource _datasource(_FakeAdapter adapter) =>
    DeliveryOrderRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

Map<String, dynamic> _order(String status, {String? customer}) => {
  'id': 'o-1',
  'order_number': 'GRD-1001',
  'restaurant_name': 'Spice Garden',
  'items': [
    {'food_name': 'Masala Dosa', 'quantity': 2, 'line_total': '260.00'},
  ],
  'delivery_address_text': '12 Beach Rd, Karaikal, Puducherry 609602',
  'status': status,
  'total_amount': '303.00',
  'customer_name': customer,
  'customer_phone': customer == null ? null : '+919876543210',
  'created_at': '2026-11-30T10:00:00Z',
};

void main() {
  test(
    'getAvailableOrders reads the job board without customer details',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': [_order('ready_for_pickup')],
        'meta': {'count': 1, 'next': null, 'previous': null},
      });

      final result = await _datasource(adapter).getAvailableOrders();

      expect(adapter.requests.single.path, '/delivery/orders/available/');
      expect(adapter.requests.single.queryParameters, {'page_size': 100});
      final order = result.items.single;
      expect(order.status, OrderStatus.readyForPickup);
      expect(order.customerName, '');
      expect(order.items.single.foodName, 'Masala Dosa');
    },
  );

  test('getAvailableOrders sends the Pilot GPS for nearby orders', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': <Map<String, dynamic>>[],
      'meta': {'count': 0, 'next': null, 'previous': null},
    });

    await _datasource(adapter).getAvailableOrders(lat: 10.93, lng: 79.84);

    expect(adapter.requests.single.queryParameters, {
      'page_size': 100,
      'lat': 10.93,
      'lng': 79.84,
    });
  });

  test('acceptOrder posts #41 and gets the customer details back', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': _order('out_for_delivery', customer: 'Asha'),
    });

    final order = await _datasource(adapter).acceptOrder('o-1');

    final req = adapter.requests.single;
    expect([req.method, req.path], ['POST', '/delivery/orders/o-1/accept/']);
    expect(order.status, OrderStatus.outForDelivery);
    expect(order.customerName, 'Asha');
  });

  test('declineOrder posts #127', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {'declined': true},
    });

    await _datasource(adapter).declineOrder('o-1');

    final req = adapter.requests.single;
    expect([req.method, req.path], ['POST', '/delivery/orders/o-1/decline/']);
  });

  test('an order another rider took (409) is a ServerException', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {
        'code': 'conflict',
        'message': 'Another rider already took this order.',
      },
    });

    expect(
      _datasource(adapter).acceptOrder('o-1'),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          contains('Another rider'),
        ),
      ),
    );
  });

  test('getMyDeliveries reads #42', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [
        _order('out_for_delivery', customer: 'Asha'),
        {
          ..._order('delivered', customer: 'Ravi'),
          'id': 'o-0',
          'customer_phone': null,
        },
      ],
      'meta': {'count': 2, 'next': null, 'previous': null},
    });

    final result = await _datasource(adapter).getMyDeliveries();

    expect(adapter.requests.single.path, '/delivery/orders/mine/');
    expect(result.items.map((o) => o.status), [
      OrderStatus.outForDelivery,
      OrderStatus.delivered,
    ]);
    expect(result.items[0].customerPhone, '+919876543210');
    expect(result.items[1].customerPhone, ''); // hidden once delivered
  });

  test(
    'markDelivered posts #43 and parses the delivered, paid order',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {
          ..._order('delivered', customer: 'Asha'),
          'payment_status': 'paid',
          'customer_phone': null,
        },
      });

      final order = await _datasource(
        adapter,
      ).markDelivered('o-1', latitude: 10.92, longitude: 79.83);

      final req = adapter.requests.single;
      expect([req.method, req.path], ['POST', '/delivery/orders/o-1/deliver/']);
      expect(req.data, {'latitude': 10.92, 'longitude': 79.83});
      expect(order.status, OrderStatus.delivered);
      expect(order.paymentStatus, 'paid');
    },
  );

  test(
    'delivering an order that was cancelled meanwhile (409) is a ServerException',
    () async {
      final adapter = _FakeAdapter(409, {
        'success': false,
        'error': {
          'code': 'conflict',
          'message': "This order is cancelled and can't be marked delivered.",
        },
      });

      expect(
        _datasource(
          adapter,
        ).markDelivered('o-1', latitude: 10.92, longitude: 79.83),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            contains('cancelled'),
          ),
        ),
      );
    },
  );

  test(
    '#70 sends the point as 6-decimal strings and drops an unknown heading',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {'order_id': 'o-1', 'recorded_at': '2026-12-21T10:00:00Z'},
      });

      await _datasource(
        adapter,
      ).shareLocation(latitude: 10.92012345, longitude: 79.8312, heading: -1);

      final req = adapter.requests.single;
      expect(
        [req.method, req.path],
        ['PUT', '/delivery/partners/me/location/'],
      );
      expect(req.data, {'latitude': '10.920123', 'longitude': '79.831200'});
    },
  );

  test(
    '#70 with no delivery in progress (409) is a conflict ServerException',
    () async {
      final adapter = _FakeAdapter(409, {
        'success': false,
        'error': {
          'code': 'conflict',
          'message':
              "You have no delivery in progress, so your location isn't shared.",
        },
      });

      expect(
        _datasource(adapter).shareLocation(latitude: 10.9, longitude: 79.8),
        throwsA(
          isA<ServerException>().having((e) => e.code, 'code', 'conflict'),
        ),
      );
    },
  );

  test('#71 parses the pins; a missing drop-off or rider stays null', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'order_id': 'o-1',
        'status': 'out_for_delivery',
        'restaurant': {'latitude': '10.925000', 'longitude': '79.838000'},
        'delivery': null,
        'rider': {
          'latitude': '10.920100',
          'longitude': '79.831200',
          'heading': '45.00',
          'recorded_at': '2026-12-21T10:00:00Z',
        },
      },
    });

    final t = await _datasource(adapter).getTracking('o-1');

    expect(adapter.requests.single.path, '/orders/o-1/tracking/');
    expect(
      t.restaurant,
      const MapPointModel(latitude: 10.925, longitude: 79.838),
    );
    expect(t.delivery, isNull);
    expect(t.rider, const MapPointModel(latitude: 10.9201, longitude: 79.8312));
    expect(t.riderRecordedAt, isNotNull);
  });

  group('trip pay', () {
    test(
      '#40 rider_pay is the Pilot\'s earning, not the customer delivery fee',
      () async {
        final adapter = _FakeAdapter(200, {
          'success': true,
          'data': [
            {
              ..._order('ready_for_pickup'),
              'delivery_fee': '29.66',
              'rider_pay': '29.00',
            },
          ],
          'meta': {'count': 1, 'next': null, 'previous': null},
        });

        final order = (await _datasource(
          adapter,
        ).getAvailableOrders()).items.single;

        expect(order.riderPay, 29.0);
        expect(order.deliveryFee, 29.66);
        expect(order.tripPay, 29.0);
      },
    );

    test('an order without rider_pay falls back to the delivery fee', () {
      final order = OrderModel.fromJson({
        ..._order('delivered'),
        'delivery_fee': '30.00',
        'rider_pay': null,
      });

      expect(order.riderPay, isNull);
      expect(order.tripPay, 30.0);
    });

    testWidgets('the job board card shows trip pay', (tester) async {
      final order = OrderModel.fromJson({
        ..._order('ready_for_pickup'),
        'delivery_fee': '29.66',
        'rider_pay': '29.00',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeliveryOrderCard(order: order)),
        ),
      );

      expect(find.text('Trip pay'), findsOneWidget);
      expect(find.textContaining('29.00'), findsOneWidget);
      expect(find.textContaining('29.66'), findsNothing);
    });
  });

  test('markArrived sends the GPS fix; too far comes back as too_far', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {
        'code': 'too_far',
        'message':
            "You're 1.2 km from the restaurant. Reach it first, then tap Arrived.",
        'details': {
          'distance_m': ['1200'],
        },
      },
    });
    await expectLater(
      _datasource(adapter).markArrived('o-1', latitude: 10.9, longitude: 79.8),
      throwsA(
        isA<ServerException>()
            .having((e) => e.code, 'code', 'too_far')
            .having((e) => e.message, 'message', contains('1.2 km')),
      ),
    );
    final req = adapter.requests.single;
    expect([req.method, req.path], ['POST', '/delivery/orders/o-1/arrived/']);
    expect(req.data, {'latitude': 10.9, 'longitude': 79.8});
  });
}
