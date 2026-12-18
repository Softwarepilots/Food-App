import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/dashboard/data/datasources/dashboard_remote_datasource.dart';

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

DashboardRemoteDataSource _datasource(_FakeAdapter adapter) =>
    DashboardRemoteDataSource(Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = adapter);

void main() {
  test('getDashboard parses the figures, decimals sent as strings', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'restaurant_name': 'Spice Garden',
        'display_status': 'open',
        'today_orders_count': 12,
        'pending_orders_count': 2,
        'completed_orders_count': 9,
        'cancellation_rate_percent': '8.3',
        'rating': '4.50',
        'today_sales': '2450.00',
        'average_order_value': '272.22',
      },
    });

    final d = await _datasource(adapter).getDashboard('r-1');

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/restaurants/r-1/dashboard/');
    expect(d.todayOrdersCount, 12);
    expect(d.cancellationRatePercent, 8.3);
    expect(d.todaySales, 2450.0);
    expect(d.averageOrderValue, 272.22);
  });

  test("another owner's restaurant comes back as 404", () async {
    final adapter = _FakeAdapter(404, {
      'success': false,
      'error': {'code': 'not_found', 'message': 'Restaurant not found.', 'details': {}},
    });

    await expectLater(_datasource(adapter).getDashboard('r-2'), throwsA(isA<AppException>()));
  });
}
