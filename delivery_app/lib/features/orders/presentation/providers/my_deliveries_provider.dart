import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/order_sounds.dart';
import '../../data/models/order_model.dart';
import '../../../earnings/presentation/providers/earnings_provider.dart';
import '../../../profile/presentation/providers/partner_provider.dart';
import '../../../settings/presentation/providers/pilot_settings_provider.dart';
import 'available_orders_provider.dart';

class MyDeliveriesState extends Equatable {
  final List<OrderModel> orders;
  final bool isLoading;
  final Failure? failure;

  /// [orders] are the last saved list, not yet confirmed by the server. Shown, but nothing
  /// acts on them (e.g. location sharing waits for the fresh list).
  final bool fromCache;

  const MyDeliveriesState({
    this.orders = const [],
    this.isLoading = false,
    this.failure,
    this.fromCache = false,
  });

  MyDeliveriesState copyWith({
    List<OrderModel>? orders,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
    bool? fromCache,
  }) {
    return MyDeliveriesState(
      orders: orders ?? this.orders,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
      fromCache: fromCache ?? this.fromCache,
    );
  }

  @override
  List<Object?> get props => [orders, isLoading, failure, fromCache];
}

/// Fetches the partner's own assigned orders (unfiltered — the screen splits
/// active vs. history client-side via `status.isActive`, mirroring the
/// restaurant app's order tabs). Refreshed on load and pull-to-refresh; no
/// polling needed since the partner drives these transitions themselves.
class MyDeliveriesNotifier extends Notifier<MyDeliveriesState> {
  /// Each order's status at the last real fetch; null until the first one, so a change
  /// made while the app was closed never plays a sound on opening.
  Map<String, OrderStatus>? _lastStatuses;

  @override
  MyDeliveriesState build() {
    Future.microtask(refresh);
    // The last saved list shows at once; the screen keeps it while the fresh one loads.
    final cached = ref
        .read(deliveryOrderRemoteDataSourceProvider)
        .cachedMyDeliveries();
    return MyDeliveriesState(
      orders: cached?.items ?? const [],
      isLoading: true,
      fromCache: cached != null,
    );
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final result = await ref
          .read(deliveryOrderRemoteDataSourceProvider)
          .getMyDeliveries();
      _soundIfCancelled(result.items);
      state = state.copyWith(
        orders: result.items,
        isLoading: false,
        fromCache: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  /// The cancelled sound for one of the Pilot's orders that got cancelled (by an admin)
  /// since the last fetch.
  void _soundIfCancelled(List<OrderModel> orders) {
    final before = _lastStatuses;
    _lastStatuses = {for (final o in orders) o.id: o.status};
    if (before == null) return;
    for (final order in orders) {
      final was = before[order.id];
      if (was != null &&
          was != OrderStatus.cancelled &&
          order.status == OrderStatus.cancelled) {
        playOrderSound(ref, order.id, OrderSound.cancelled);
      }
    }
  }

  /// #124: at the restaurant. The restaurant's app now shows "<name> has arrived".
  Future<void> markArrived(String orderId) => _step(
    orderId,
    () => ref.read(deliveryOrderRemoteDataSourceProvider).markArrived(orderId),
  );

  /// #125: the code from the restaurant. Out for delivery from here, so location sharing
  /// (it follows out-for-delivery orders) starts with the new state.
  Future<void> pickUp(String orderId, String code) => _step(
    orderId,
    () => ref.read(deliveryOrderRemoteDataSourceProvider).pickUp(orderId, code),
  );

  /// One server step on an order: swap in the server's copy; on any error reload (e.g. an
  /// admin cancelled it) and rethrow so the screen shows the message.
  Future<void> _step(String orderId, Future<OrderModel> Function() call) async {
    final OrderModel updated;
    try {
      updated = await call();
    } catch (e) {
      if (e is! ValidationException) unawaited(refresh()); // a wrong code changes nothing
      rethrow;
    }
    state = state.copyWith(
      orders: [
        for (final order in state.orders)
          if (order.id == orderId) updated else order,
      ],
    );
  }

  Future<void> markDelivered(String orderId) async {
    final OrderModel updated;
    try {
      updated = await ref
          .read(deliveryOrderRemoteDataSourceProvider)
          .markDelivered(orderId);
    } catch (_) {
      // e.g. 409: an admin cancelled it meanwhile. Reload so the card shows the real status.
      unawaited(refresh());
      rethrow;
    }
    state = state.copyWith(
      orders: [
        for (final order in state.orders)
          if (order.id == orderId) updated else order,
      ],
    );
    // The server put the rider back online with one more delivery: the board resumes
    // and the Profile switch unlocks.
    unawaited(ref.read(myPartnerProfileProvider.notifier).refresh());
    // The trip pay just counted towards today's / this month's earnings.
    ref.invalidate(earningsProvider);
  }
}

/// Plays an order sound unless Settings → Notification sound is off.
void playOrderSound(Ref ref, String orderId, OrderSound sound) {
  if (!(ref.read(pilotSettingsProvider).valueOrNull?.notificationSound ??
      true)) {
    return;
  }
  unawaited(ref.read(orderSoundsProvider).play(orderId, sound));
}

final myDeliveriesProvider =
    NotifierProvider<MyDeliveriesNotifier, MyDeliveriesState>(
      MyDeliveriesNotifier.new,
    );
