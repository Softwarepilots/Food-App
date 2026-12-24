import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/network/api_response.dart';
import 'package:foodapp_customer/features/orders/data/models/order_model.dart';
import 'package:foodapp_customer/features/orders/domain/repositories/order_repository.dart';
import 'package:foodapp_customer/features/orders/presentation/providers/order_list_provider.dart';
import 'package:foodapp_customer/features/orders/presentation/providers/order_repository_provider.dart';

OrderModel _order(String id) => OrderModel.fromJson({
  'id': id,
  'order_number': 'GRD-$id',
  'created_at': '2026-11-30T10:00:00Z',
});

/// Serves fixed pages; only getOrders is used by the list.
class _FakeRepo implements OrderRepository {
  _FakeRepo(this.pages);

  final Map<int, List<String>> pages;

  @override
  Future<PaginatedResult<OrderModel>> getOrders({int page = 1}) async =>
      PaginatedResult(
        items: [for (final id in pages[page] ?? const <String>[]) _order(id)],
        meta: ApiMeta(
          count: 99,
          next: pages.containsKey(page + 1) ? 'more' : null,
        ),
      );

  @override
  PaginatedResult<OrderModel>? cachedOrders() => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test(
    'loading the next page skips orders already shown (a new order shifts pages)',
    () async {
      final repo = _FakeRepo({
        1: ['o-5', 'o-4'],
        // o-4 moved to page 2 because a new order arrived in between.
        2: ['o-4', 'o-3'],
      });
      final container = ProviderContainer(
        overrides: [orderRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(orderListProvider.notifier);
      await notifier.loadFirstPage();
      await notifier.loadNextPage();

      final ids = container
          .read(orderListProvider)
          .orders
          .map((o) => o.id)
          .toList();
      expect(ids, ['o-5', 'o-4', 'o-3']);
    },
  );
}
