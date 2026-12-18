import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/features/dashboard/data/datasources/dashboard_remote_datasource.dart';
import 'package:garuda_admin/features/orders/data/datasources/admin_order_remote_datasource.dart';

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

Dio _dio(_FakeAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

void main() {
  test('getStats reads the 16 figures from #44', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'users': {
          'total': 1520,
          'customer': 1400,
          'restaurant_owner': 80,
          'delivery_partner': 38,
          'admin': 2,
        },
        'restaurants': {
          'total': 80,
          'pending': 6,
          'approved': 70,
          'rejected': 4,
        },
        'orders': {
          'active': 23,
          'today_count': 310,
          'today_revenue': '128450.00',
          'total': 48210,
        },
        'delivery': {'online': 17, 'unverified': 5, 'total': 38},
      },
    });

    final s = await DashboardRemoteDataSource(_dio(adapter)).getStats();

    expect(adapter.requests.single.path, '/dashboard/stats/');
    expect(s.users.total, 1520);
    expect(s.restaurants.pending, 6);
    expect(s.orders.todayRevenue, 128450.0);
    expect(s.delivery.unverified, 5);
  });

  test(
    'getOrders reads #52 and sends the status filter only when set',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': [
          {
            'id': 'o-1',
            'order_number': 'GRD-1001',
            'restaurant_name': 'Spice Garden',
            'customer_name': 'Priya',
            'status': 'delivered',
            'total_amount': '282.00',
            'created_at': '2026-11-30T10:00:00Z',
          },
        ],
        'meta': {'count': 1, 'next': null, 'previous': null},
      });
      final ds = AdminOrderRemoteDataSource(_dio(adapter));

      final result = await ds.getOrders(status: 'delivered');
      await ds.getOrders();

      expect(adapter.requests[0].path, '/orders/admin/all/');
      expect(adapter.requests[0].queryParameters, {
        'status': 'delivered',
        'page_size': 100,
      });
      expect(adapter.requests[1].queryParameters, {'page_size': 100});
      final o = result.items.single;
      expect(o.orderNumber, 'GRD-1001');
      expect(o.customerName, 'Priya');
      expect(o.totalAmount, 282.0);
    },
  );
}
