import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/storage/api_cache.dart';
import 'package:garuda_admin/core/storage/secure_storage_service.dart';
import 'package:garuda_admin/features/dashboard/data/datasources/dashboard_remote_datasource.dart';

/// The dashboard shows its last saved figures at once, then the fresh ones. On the web the
/// saved copy sits in localStorage, so owners' phone numbers are never written to it.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body);

  final Map<String, dynamic> body;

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

const _stats = {
  'success': true,
  'data': {
    'users': {'total': 12},
    'top_restaurants': [
      {
        'id': 'r-1',
        'name': 'Spice Garden',
        'owner_phone': '+919876543210',
        'city': 'Karaikal',
        'average_rating': '4.50',
        'commission_rate_percent': '10.00',
        'completed_orders': 30,
        'is_active': true,
      },
    ],
  },
};

void main() {
  test('reads back what was written, and nothing after clear', () async {
    final cache = ApiCache.memory()..write('k', {'data': 7});
    expect(cache.read('k', (body) => body['data'] as int), 7);
    await cache.clear();
    expect(cache.read('k', (body) => body['data'] as int), isNull);
  });

  test('#44 is saved for next time, without owner phone numbers', () async {
    final cache = ApiCache.memory();
    final ds = DashboardRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = _FakeAdapter(_stats),
      cache: cache,
    );
    expect(ds.cachedStats(), isNull);

    final fresh = await ds.getStats();
    expect(fresh.topRestaurants.single.ownerPhone, '+919876543210');

    final saved = ds.cachedStats()!;
    expect(saved.topRestaurants.single.name, 'Spice Garden');
    expect(saved.topRestaurants.single.ownerPhone, isEmpty);
  });

  test('ending the session wipes the saved replies', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final cache = ApiCache.memory()..write('k', {'data': 1});
    await SecureStorageService(cache: cache).clear();
    expect(cache.read('k', (body) => body['data'] as int), isNull);
  });
}
