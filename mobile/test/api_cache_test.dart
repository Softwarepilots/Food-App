import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/storage/api_cache.dart';
import 'package:foodapp_customer/core/storage/secure_storage_service.dart';
import 'package:foodapp_customer/features/checkout/data/datasources/address_remote_datasource.dart';
import 'package:foodapp_customer/features/restaurants/data/datasources/restaurant_remote_datasource.dart';

/// Screens show the last saved reply at once, then the fresh one; the saved replies go
/// when the session ends.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body);

  Map<String, dynamic> body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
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

Map<String, dynamic> _address(String id, {bool isDefault = false}) => {
  'id': id,
  'label': 'home',
  'address_line1': '12 Beach Rd',
  'city': 'Karaikal',
  'state': 'Puducherry',
  'pincode': '609602',
  'is_default': isDefault,
};

void main() {
  test('reads back what was written, and nothing after clear', () async {
    final cache = ApiCache.memory();
    cache.write('k', {'data': 7});
    expect(cache.read('k', (body) => body['data'] as int), 7);
    await cache.clear();
    expect(cache.read('k', (body) => body['data'] as int), isNull);
  });

  test(
    'cachedStream: saved value first, then fresh; offline keeps the saved one',
    () async {
      expect(await cachedStream(1, () async => 2).toList(), [1, 2]);
      expect(
        await cachedStream<int>(
          1,
          () => Future.error(Exception('offline')),
        ).toList(),
        [1],
      );
    },
  );

  test(
    'addresses: the saved list follows a new default and a delete',
    () async {
      final cache = ApiCache.memory();
      final adapter = _FakeAdapter({
        'success': true,
        'data': [_address('a-1', isDefault: true), _address('a-2')],
      });
      final ds = AddressRemoteDataSource(_dio(adapter), cache: cache);
      expect(ds.cachedAddresses(), isNull);

      await ds.getAddresses();
      expect(ds.cachedAddresses()!.map((a) => a.id), ['a-1', 'a-2']);

      adapter.body = {
        'success': true,
        'data': _address('a-2', isDefault: true),
      };
      await ds.setDefault('a-2');
      final saved = ds.cachedAddresses()!;
      expect(saved.first.id, 'a-2');
      expect(saved.where((a) => a.isDefault).map((a) => a.id), ['a-2']);

      adapter.body = {'success': true, 'data': null};
      await ds.deleteAddress('a-1');
      expect(ds.cachedAddresses()!.map((a) => a.id), ['a-2']);
    },
  );

  test(
    'restaurants: the plain list is saved per place, a search is not',
    () async {
      final cache = ApiCache.memory();
      final adapter = _FakeAdapter({
        'success': true,
        'data': [
          {'id': 'r-1', 'name': 'Spice Garden'},
        ],
        'meta': {'count': 1},
      });
      final ds = RestaurantRemoteDataSource(_dio(adapter), cache: cache);

      await ds.getRestaurants(lat: 10.9254, lng: 79.838);
      expect(
        ds.cachedRestaurants(lat: 10.9254, lng: 79.838)!.items.single.id,
        'r-1',
      );
      expect(ds.cachedRestaurants(lat: 12.0, lng: 80.0), isNull);

      await ds.getRestaurants(search: 'dosa');
      expect(ds.cachedRestaurants(search: 'dosa'), isNull);
    },
  );

  test('ending the session wipes the saved replies', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final cache = ApiCache.memory()..write('k', {'data': 1});
    await SecureStorageService(cache: cache).clear();
    expect(cache.read('k', (body) => body['data'] as int), isNull);
  });
}
