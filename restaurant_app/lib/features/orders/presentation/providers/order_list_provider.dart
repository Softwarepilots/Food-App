import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/providers/order_sounds.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/order_remote_datasource.dart';
import '../../data/models/order_model.dart';
import '../../../settings/presentation/providers/partner_settings_provider.dart';

const _pollInterval = Duration(seconds: 20);

final orderRemoteDataSourceProvider = Provider<OrderRemoteDataSource>((ref) {
  return OrderRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

class OrderListState extends Equatable {
  final List<OrderModel> orders;
  final bool isLoading;
  final Failure? failure;

  const OrderListState({
    this.orders = const [],
    this.isLoading = false,
    this.failure,
  });

  OrderListState copyWith({
    List<OrderModel>? orders,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return OrderListState(
      orders: orders ?? this.orders,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [orders, isLoading, failure];
}

/// Polls the owner's incoming orders on an interval so new orders and
/// customer cancellations show up without a manual pull-to-refresh.
class OrderListNotifier extends Notifier<OrderListState> {
  Set<String>? _lastSeenPlacedIds;

  /// Each order's status at the last real poll; null until the first one, so a change
  /// made while the app was closed never plays a sound on opening.
  Map<String, OrderStatus>? _lastStatuses;

  @override
  OrderListState build() {
    Future.microtask(refresh);
    final timer = Timer.periodic(_pollInterval, (_) => refresh());
    ref.onDispose(timer.cancel);
    // The last saved list shows at once. Still `isLoading`, so the New Order Request and the
    // alert sound wait for the first real poll (saved orders may be long accepted).
    final cached = ref
        .read(orderRemoteDataSourceProvider)
        .cachedRestaurantOrders();
    return OrderListState(orders: cached ?? const [], isLoading: true);
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final result = await ref
          .read(orderRemoteDataSourceProvider)
          .getRestaurantOrders();
      _notifyIfNewOrders(result.items);
      _soundIfCancelled(result.items);
      state = state.copyWith(orders: result.items, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  /// Plays an alert sound when a poll tick turns up an order that wasn't
  /// there last tick — skipped on the very first load so opening the app
  /// doesn't blast a sound for orders that were already sitting there.
  void _notifyIfNewOrders(List<OrderModel> orders) {
    final placedIds = orders
        .where((o) => o.status == OrderStatus.placed)
        .map((o) => o.id)
        .toSet();
    final previous = _lastSeenPlacedIds;
    final arrived = previous == null
        ? const <String>{}
        : placedIds.difference(previous);
    // The Garuda eagle (Android plays nothing for SystemSoundType.alert); one sound even
    // when several orders land in the same poll.
    if (arrived.isNotEmpty) _playSound(arrived.first, OrderSound.newOrder);
    // The 3-minute ring ends once its order is answered anywhere: accepted (here, on another
    // phone or by Auto Accept), rejected, cancelled by the customer or expired.
    final sounds = ref.read(orderSoundsProvider);
    for (final id in previous?.difference(placedIds) ?? const <String>{}) {
      unawaited(sounds.stop(id));
    }
    _lastSeenPlacedIds = placedIds;
  }

  /// Rings for [orderId] while its New Order Request is up (a no-op if it already rang, e.g.
  /// from this poll). Covers opening the app from the push, whose ring the tray clear stopped.
  void ringNewOrder(String orderId) => _playSound(orderId, OrderSound.newOrder);

  /// The cancelled sound for an order the customer (or the backend) cancelled since the
  /// last poll. The owner's own reject plays it from [advanceStatus] instead.
  void _soundIfCancelled(List<OrderModel> orders) {
    final before = _lastStatuses;
    _lastStatuses = {for (final o in orders) o.id: o.status};
    if (before == null) return;
    for (final order in orders) {
      final was = before[order.id];
      if (was != null &&
          was != OrderStatus.cancelled &&
          order.status == OrderStatus.cancelled) {
        _playSound(order.id, OrderSound.cancelled);
      }
    }
  }

  /// Settings → New order sound switches these off too.
  void _playSound(String orderId, OrderSound sound, {bool ring = true}) {
    if (!(ref.read(partnerSettingsProvider).valueOrNull?.newOrderSound ??
        true)) {
      return;
    }
    unawaited(ref.read(orderSoundsProvider).play(orderId, sound, ring: ring));
  }

  Future<void> advanceStatus(
    String orderId,
    OrderStatus newStatus, {
    int? prepTimeMinutes,
  }) async {
    final OrderModel updated;
    try {
      updated = await ref
          .read(orderRemoteDataSourceProvider)
          .updateStatus(orderId, newStatus, prepTimeMinutes: prepTimeMinutes);
    } catch (_) {
      // e.g. 409: the customer cancelled first. Reload so the card shows the real status;
      // the screen still shows the error in a SnackBar.
      unawaited(refresh());
      rethrow;
    }
    state = state.copyWith(
      orders: [
        for (final order in state.orders)
          if (order.id == orderId) updated else order,
      ],
    );
    if (newStatus == OrderStatus.accepted) {
      // The owner's own accept is silent: it ends the new-order ring (also stopped by the
      // dashboard when the request closes), the eagle doesn't play again.
      unawaited(ref.read(orderSoundsProvider).stop(orderId));
    } else if (newStatus == OrderStatus.cancelled) {
      // The owner's own reject: once, not the 30 s ring.
      _playSound(orderId, OrderSound.cancelled, ring: false);
    }
  }
}

final orderListProvider = NotifierProvider<OrderListNotifier, OrderListState>(
  OrderListNotifier.new,
);

/// Order History's filter chips. "New" is there because the Orders tab is also where the
/// owner finds orders still waiting to be accepted (the mock only has All / Preparing /
/// Delivered). "Preparing" means "still at the restaurant": accepted, cooking or packed.
enum OrderHistoryFilter { all, newOrders, preparing, delivered }

extension OrderHistoryFilterX on OrderHistoryFilter {
  String get label {
    switch (this) {
      case OrderHistoryFilter.all:
        return 'All';
      case OrderHistoryFilter.newOrders:
        return 'New';
      case OrderHistoryFilter.preparing:
        return 'Preparing';
      case OrderHistoryFilter.delivered:
        return 'Delivered';
    }
  }

  bool matches(OrderStatus status) {
    switch (this) {
      case OrderHistoryFilter.all:
        return true;
      case OrderHistoryFilter.newOrders:
        return status == OrderStatus.placed;
      case OrderHistoryFilter.preparing:
        return status == OrderStatus.accepted ||
            status == OrderStatus.preparing ||
            status == OrderStatus.readyForPickup;
      case OrderHistoryFilter.delivered:
        return status == OrderStatus.delivered;
    }
  }

  List<OrderModel> apply(List<OrderModel> orders) => [
    for (final order in orders)
      if (matches(order.status)) order,
  ];
}

class OrderHistoryFilterNotifier extends Notifier<OrderHistoryFilter> {
  @override
  OrderHistoryFilter build() => OrderHistoryFilter.all;

  void select(OrderHistoryFilter filter) => state = filter;
}

/// Kept in a provider (not widget state) so the chosen chip survives switching tabs, and
/// Home's "Today's Orders" card can open the list on a given filter.
final orderHistoryFilterProvider =
    NotifierProvider<OrderHistoryFilterNotifier, OrderHistoryFilter>(
      OrderHistoryFilterNotifier.new,
    );

/// Home's live tiles, counted from the polled order list (#29): how many orders are in the
/// kitchen and on the road right now. Delivered-today comes from #33 instead, which counts
/// the whole day rather than just the polled page.
class ActiveOrderCounts extends Equatable {
  final int waiting;
  final int preparing;
  final int outForDelivery;

  const ActiveOrderCounts({
    this.waiting = 0,
    this.preparing = 0,
    this.outForDelivery = 0,
  });

  factory ActiveOrderCounts.from(List<OrderModel> orders) {
    var waiting = 0;
    var preparing = 0;
    var outForDelivery = 0;
    for (final order in orders) {
      if (order.status == OrderStatus.placed) waiting++;
      if (OrderHistoryFilter.preparing.matches(order.status)) preparing++;
      if (order.status == OrderStatus.outForDelivery) outForDelivery++;
    }
    return ActiveOrderCounts(
      waiting: waiting,
      preparing: preparing,
      outForDelivery: outForDelivery,
    );
  }

  @override
  List<Object?> get props => [waiting, preparing, outForDelivery];
}

final activeOrderCountsProvider = Provider<ActiveOrderCounts>((ref) {
  return ActiveOrderCounts.from(
    ref.watch(orderListProvider.select((s) => s.orders)),
  );
});
