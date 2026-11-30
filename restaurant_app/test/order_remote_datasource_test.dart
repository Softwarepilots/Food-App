import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/orders/data/datasources/order_remote_datasource.dart';
import 'package:garuda_partner/features/orders/data/models/order_model.dart';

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

const _order = {
  'id': 'o-1',
  'order_number': 'GRD-1001',
  'items': [
    {
      'food_name': 'Masala Dosa',
      'variant_name': null,
      'addon_names': ['Chutney'],
      'quantity': 2,
      'line_total': '260.00',
      'notes': 'No onion',
    },
  ],
  'customer_name': 'Asha',
  'customer_phone': '+919876543210',
  'delivery_address_text': '12 Beach Rd, Karaikal, Puducherry 609602',
  'status': 'accepted',
  'payment_status': 'pending',
  'payment_method': 'cod',
  'total_amount': '303.00',
  'created_at': '2026-11-30T10:00:00Z',
  'estimated_prep_minutes': 20,
  'accept_deadline': '2026-11-30T10:05:00Z',
};

void main() {
  test(
    'getRestaurantOrders reads one page of 100 with the customer details',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': [_order],
        'meta': {'count': 1, 'next': null, 'previous': null},
      });

      final result = await _datasource(adapter).getRestaurantOrders();

      final req = adapter.requests.single;
      expect(req.path, '/orders/restaurant-orders/');
      expect(req.queryParameters, {'page': 1, 'page_size': 100});
      expect(result.meta.count, 1);
      final order = result.items.single;
      expect(order.customerName, 'Asha');
      expect(order.status, OrderStatus.accepted);
      expect(order.items.single.addonNames, ['Chutney']);
      expect(order.totalAmount, 303.0);
    },
  );

  test('updateStatus sends the prep time only when accepting', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': _order});
    final ds = _datasource(adapter);

    await ds.updateStatus('o-1', OrderStatus.accepted, prepTimeMinutes: 20);
    await ds.updateStatus('o-1', OrderStatus.readyForPickup);

    expect(adapter.requests[0].method, 'PATCH');
    expect(adapter.requests[0].path, '/orders/o-1/status/');
    expect(adapter.requests[0].data, {
      'status': 'accepted',
      'prep_time_minutes': 20,
    });
    expect(adapter.requests[1].data, {'status': 'ready_for_pickup'});
  });

  test('a step that no longer fits (409) is a ServerException', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {
        'code': 'conflict',
        'message': "This order is cancelled and can't be moved to that step.",
      },
    });

    expect(
      _datasource(adapter).updateStatus('o-1', OrderStatus.preparing),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          contains('cancelled'),
        ),
      ),
    );
  });
}
