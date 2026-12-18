import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/features/orders/data/datasources/delivery_order_remote_datasource.dart';
import 'package:garuda_delivery/features/orders/data/models/order_model.dart';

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

      final order = await _datasource(adapter).markDelivered('o-1');

      final req = adapter.requests.single;
      expect([req.method, req.path], ['POST', '/delivery/orders/o-1/deliver/']);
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
        _datasource(adapter).markDelivered('o-1'),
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
}
