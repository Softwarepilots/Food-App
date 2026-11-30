import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/features/restaurants/data/datasources/restaurant_admin_remote_datasource.dart';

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

RestaurantAdminRemoteDataSource _datasource(_FakeAdapter adapter) =>
    RestaurantAdminRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

const _row = {
  'id': 'r-9',
  'name': 'Hotel Saravana',
  'city': 'Karaikal',
  'approval_status': 'pending',
  'is_active': true,
  'is_accepting_orders': false,
  'rejection_reason': null,
  'created_at': '2026-11-29T10:00:00Z',
};

void main() {
  test('getRestaurants sends the status filter and reads meta', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_row],
      'meta': {'count': 1, 'next': null, 'previous': null},
    });

    final page = await _datasource(
      adapter,
    ).getRestaurants(approvalStatus: 'pending');

    final sent = adapter.requests.single;
    expect(sent.method, 'GET');
    expect(sent.path, '/restaurants/admin/all/');
    expect(sent.queryParameters, {'approval_status': 'pending'});
    expect(page.items.single.isPending, isTrue);
    expect(page.items.single.rejectionReason, '');
  });

  test('All sends no filter', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [],
      'meta': {'count': 0},
    });

    await _datasource(adapter).getRestaurants();

    expect(adapter.requests.single.queryParameters, isEmpty);
  });

  test('approve posts to /approve/ and parses the row', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {..._row, 'approval_status': 'approved'},
    });

    final r = await _datasource(adapter).approve('r-9');

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, '/restaurants/r-9/approve/');
    expect(r.approvalStatus, 'approved');
  });

  test('reject posts the trimmed reason', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        ..._row,
        'approval_status': 'rejected',
        'rejection_reason': 'FSSAI mismatch',
      },
    });

    final r = await _datasource(adapter).reject('r-9', ' FSSAI mismatch ');

    expect(adapter.requests.single.path, '/restaurants/r-9/reject/');
    expect(adapter.requests.single.data, {'reason': 'FSSAI mismatch'});
    expect(r.rejectionReason, 'FSSAI mismatch');
  });

  test('deciding twice surfaces the 409', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {
        'code': 'conflict',
        'message': 'This restaurant is already approved.',
        'details': {},
      },
    });

    await expectLater(
      _datasource(adapter).approve('r-9'),
      throwsA(isA<ServerException>().having((e) => e.code, 'code', 'conflict')),
    );
  });
}
