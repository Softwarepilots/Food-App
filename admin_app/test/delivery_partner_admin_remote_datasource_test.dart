import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/features/delivery_partners/data/datasources/delivery_partner_admin_remote_datasource.dart';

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

DeliveryPartnerAdminRemoteDataSource _datasource(_FakeAdapter adapter) =>
    DeliveryPartnerAdminRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

const _row = {
  'user_id': 'u-9',
  'full_name': 'Karthik',
  'phone_number': '+919811112222',
  'vehicle_type': 'motorcycle',
  'vehicle_number': 'PY02 AB 1234',
  'status': 'offline',
  'is_verified': true,
  'total_deliveries': 0,
  'rating_avg': '0.00',
};

void main() {
  test('getPartners filters by verification and maps user_id', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_row],
      'meta': {'count': 1, 'next': null, 'previous': null},
    });
    final ds = _datasource(adapter);

    final result = await ds.getPartners(isVerified: false);
    await ds.getPartners();

    expect(adapter.requests[0].path, '/delivery/admin/partners/');
    expect(adapter.requests[0].queryParameters, {
      'is_verified': false,
      'page_size': 100,
    });
    expect(adapter.requests[1].queryParameters, {'page_size': 100}); // "All"
    expect(result.items.single.id, 'u-9');
    expect(result.items.single.fullName, 'Karthik');
  });

  test('setVerified posts #51 and returns the updated row', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': _row});

    final updated = await _datasource(adapter).setVerified('u-9', true);

    final req = adapter.requests.single;
    expect(
      [req.method, req.path],
      ['POST', '/delivery/admin/partners/u-9/verify/'],
    );
    expect(req.data, {'is_verified': true});
    expect(updated.isVerified, isTrue);
  });

  test('unverifying a rider on a delivery (409) is a ServerException', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {
        'code': 'conflict',
        'message':
            "This rider is on a delivery. Unverify them after it's delivered.",
      },
    });

    expect(
      _datasource(adapter).setVerified('u-9', false),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          contains('on a delivery'),
        ),
      ),
    );
  });
}
