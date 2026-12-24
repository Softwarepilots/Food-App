import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/storage/api_cache.dart';
import 'package:garuda_partner/core/storage/secure_storage_service.dart';
import 'package:garuda_partner/features/restaurant/data/datasources/restaurant_remote_datasource.dart';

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

Map<String, dynamic> _restaurant({required bool accepting}) => {
  'id': 'r-1',
  'name': 'Spice Garden',
  'address_line': '4 Market St',
  'city': 'Karaikal',
  'average_rating': '0.00',
  'total_reviews': 0,
  'is_active': true,
  'is_accepting_orders': accepting,
  'approval_status': 'approved',
  'display_status': 'open',
};

/// Shows a saved number first, then whatever [fresh] completes with.
class _Counter extends AsyncNotifier<int> {
  _Counter(this.cached, this.fresh);

  final int? cached;
  final Completer<int> fresh;

  @override
  FutureOr<int> build() => cachedThenFresh(
    ref,
    cached: cached,
    fetch: () => fresh.future,
    onFresh: (value) => state = AsyncValue.data(value),
  );
}

void main() {
  test('reads back what was written, and nothing after clear', () async {
    final cache = ApiCache.memory();
    cache.write('k', {'data': 7});
    expect(cache.read('k', (body) => body['data'] as int), 7);
    await cache.clear();
    expect(cache.read('k', (body) => body['data'] as int), isNull);
  });

  test('an entry that no longer parses is skipped, not thrown', () {
    final cache = ApiCache.memory()..write('k', {'data': 'not a number'});
    expect(cache.read('k', (body) => body['data'] as int), isNull);
  });

  test(
    'the datasource saves #31 and updates keep the saved copy in step',
    () async {
      final cache = ApiCache.memory();
      final adapter = _FakeAdapter({
        'success': true,
        'data': [_restaurant(accepting: false)],
      });
      final ds = RestaurantRemoteDataSource(
        Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
          ..httpClientAdapter = adapter,
        cache: cache,
      );
      expect(ds.cachedMyRestaurants(), isNull);

      await ds.getMyRestaurants();
      expect(ds.cachedMyRestaurants()!.single.isAcceptingOrders, isFalse);

      adapter.body = {'success': true, 'data': _restaurant(accepting: true)};
      await ds.updateStatus(restaurantId: 'r-1', isAcceptingOrders: true);
      expect(ds.cachedMyRestaurants()!.single.isAcceptingOrders, isTrue);
    },
  );

  test(
    'cachedThenFresh shows the saved value at once, then the fresh one',
    () async {
      final fresh = Completer<int>();
      final provider = AsyncNotifierProvider<_Counter, int>(
        () => _Counter(1, fresh),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(provider), const AsyncValue.data(1));
      fresh.complete(2);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(provider).value, 2);
    },
  );

  test('a failed refresh keeps the saved value on screen', () async {
    final fresh = Completer<int>();
    final provider = AsyncNotifierProvider<_Counter, int>(
      () => _Counter(1, fresh),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);

    container.read(provider);
    fresh.completeError(Exception('offline'));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(provider), const AsyncValue.data(1));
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
      expect(
        cachedStream<int>(null, () => Future.error(Exception('x'))).toList(),
        throwsException,
      );
    },
  );

  test('ending the session wipes the saved replies', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final cache = ApiCache.memory()..write('k', {'data': 1});
    await SecureStorageService(cache: cache).clear();
    expect(cache.read('k', (body) => body['data'] as int), isNull);
  });
}
