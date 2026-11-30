import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/checkout/data/datasources/address_remote_datasource.dart';
import 'package:foodapp_customer/features/checkout/data/models/address_model.dart';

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

AddressRemoteDataSource _datasource(_FakeAdapter adapter) =>
    AddressRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

const _home = {
  'id': 'ad-1',
  'label': 'home',
  'address_line1': '12 Beach Rd',
  'address_line2': null,
  'city': 'Karaikal',
  'state': 'Puducherry',
  'pincode': '609602',
  'latitude': null,
  'longitude': null,
  'is_default': true,
  'created_at': '2026-11-29T10:00:00Z',
};

void main() {
  test("getAddresses lists the caller's addresses", () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_home],
    });

    final list = await _datasource(adapter).getAddresses();

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/auth/addresses/');
    expect(list.single.isDefault, isTrue);
    expect(list.single.city, 'Karaikal');
  });

  test('createAddress posts the form fields', () async {
    final adapter = _FakeAdapter(201, {'success': true, 'data': _home});

    await _datasource(adapter).createAddress(
      const AddressModel(
        id: '',
        label: 'home',
        addressLine1: '12 Beach Rd',
        city: 'Karaikal',
        state: 'Puducherry',
        pincode: '609602',
        latitude: 0,
        longitude: 0,
        isDefault: false,
      ),
    );

    final sent = adapter.requests.single;
    expect(sent.method, 'POST');
    expect(sent.path, '/auth/addresses/');
    expect((sent.data as Map)['address_line1'], '12 Beach Rd');
    expect((sent.data as Map).containsKey('address_line2'), isFalse);
  });

  test('setDefault patches only is_default', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': _home});

    await _datasource(adapter).setDefault('ad-1');

    expect(adapter.requests.single.method, 'PATCH');
    expect(adapter.requests.single.path, '/auth/addresses/ad-1/');
    expect(adapter.requests.single.data, {'is_default': true});
  });

  test("deleteAddress sends DELETE; another user's id is a 404", () async {
    final ok = _FakeAdapter(200, {'success': true, 'data': null});
    await _datasource(ok).deleteAddress('ad-1');
    expect(ok.requests.single.method, 'DELETE');
    expect(ok.requests.single.path, '/auth/addresses/ad-1/');

    final missing = _FakeAdapter(404, {
      'success': false,
      'error': {
        'code': 'not_found',
        'message': 'Address not found.',
        'details': {},
      },
    });
    await expectLater(
      _datasource(missing).deleteAddress('ad-9'),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'status', 404),
      ),
    );
  });
}
