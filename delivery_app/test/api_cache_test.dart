import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/storage/api_cache.dart';
import 'package:garuda_delivery/core/storage/secure_storage_service.dart';
import 'package:garuda_delivery/features/orders/data/datasources/delivery_order_remote_datasource.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/available_orders_provider.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/my_deliveries_provider.dart';
import 'package:garuda_delivery/features/profile/data/datasources/partner_remote_datasource.dart';
import 'package:garuda_delivery/features/profile/data/models/partner_profile_model.dart';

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

Map<String, dynamic> _profile({required String status, String? upi}) => {
  'user_id': 'u1',
  'status': status,
  'is_verified': true,
  'upi_id': upi,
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

  test('#37 is saved, and #39 / #120 keep the saved profile in step', () async {
    final cache = ApiCache.memory();
    final adapter = _FakeAdapter({
      'success': true,
      'data': _profile(status: 'offline'),
    });
    final ds = PartnerRemoteDataSource(_dio(adapter), cache: cache);
    expect(ds.cachedProfile(), isNull);

    await ds.getProfile();
    expect(ds.cachedProfile()!.status, PartnerStatus.offline);

    adapter.body = {'success': true, 'data': _profile(status: 'online')};
    await ds.updateStatus('online');
    expect(ds.cachedProfile()!.status, PartnerStatus.online);

    adapter.body = {
      'success': true,
      'data': {'upi_id': 'pilot@upi'},
    };
    await ds.saveUpiId('pilot@upi');
    expect(ds.cachedProfile()!.upiId, 'pilot@upi');
    expect(ds.cachedProfile()!.status, PartnerStatus.online);
  });

  test(
    'My Deliveries shows the saved list, marked as not yet confirmed',
    () async {
      final cache = ApiCache.memory();
      final adapter = _FakeAdapter({
        'success': true,
        'data': [
          {'id': 'o1', 'order_number': 'GD1', 'status': 'out_for_delivery'},
        ],
      });
      final ds = DeliveryOrderRemoteDataSource(_dio(adapter), cache: cache);
      await ds.getMyDeliveries();

      final container = ProviderContainer(
        overrides: [
          deliveryOrderRemoteDataSourceProvider.overrideWithValue(ds),
        ],
      );
      addTearDown(container.dispose);

      final first = container.read(myDeliveriesProvider);
      expect(first.orders.single.id, 'o1');
      expect(first.isLoading, isTrue);
      expect(first.fromCache, isTrue);

      for (var i = 0; i < 50; i++) {
        if (!container.read(myDeliveriesProvider).isLoading) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final fresh = container.read(myDeliveriesProvider);
      expect(fresh.isLoading, isFalse);
      expect(fresh.fromCache, isFalse);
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
