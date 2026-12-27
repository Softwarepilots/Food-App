import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../data/models/order_model.dart';
import 'order_detail_provider.dart';
import 'order_repository_provider.dart';

class OrderListState extends Equatable {
  final List<OrderModel> orders;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final Failure? failure;
  final int page;

  const OrderListState({
    this.orders = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.failure,
    this.page = 1,
  });

  OrderListState copyWith({
    List<OrderModel>? orders,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Failure? failure,
    bool clearFailure = false,
    int? page,
  }) {
    return OrderListState(
      orders: orders ?? this.orders,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      failure: clearFailure ? null : (failure ?? this.failure),
      page: page ?? this.page,
    );
  }

  @override
  List<Object?> get props => [
    orders,
    isLoading,
    isLoadingMore,
    hasMore,
    failure,
    page,
  ];
}

class OrderListNotifier extends Notifier<OrderListState> {
  Timer? _pollTimer;
  bool _disposed = false;

  @override
  OrderListState build() {
    ref.onDispose(() {
      _disposed = true;
      _pollTimer?.cancel();
    });
    Future.microtask(loadFirstPage);
    // The last saved page shows at once; the screen keeps it while the fresh one loads.
    final cached = ref.read(orderRepositoryProvider).cachedOrders();
    return OrderListState(
      orders: cached?.items ?? const [],
      hasMore: cached?.meta.hasMore ?? true,
      isLoading: cached != null,
    );
  }

  Future<void> loadFirstPage() async {
    _pollTimer?.cancel();
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final result = await ref.read(orderRepositoryProvider).getOrders(page: 1);
      state = state.copyWith(
        orders: result.items,
        isLoading: false,
        page: 1,
        hasMore: result.meta.hasMore,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    } finally {
      _scheduleNextPoll(); // even after a failure, so the list recovers by itself (N23)
    }
  }

  /// One poll tick: page 1 again, laid over what is already loaded, so pages the user
  /// scrolled to stay put. A failed poll is silent (the list keeps its data) and the
  /// next tick is still scheduled (N23).
  Future<void> _poll() async {
    try {
      final result = await ref.read(orderRepositoryProvider).getOrders(page: 1);
      // Only polls compare (not the first load), so opening the app never plays a sound
      // for a change that happened while it was closed.
      final before = {for (final o in state.orders) o.id: o.status};
      for (final order in result.items) {
        final was = before[order.id];
        if (was != null) playOrderSound(ref, was, order);
      }
      final fresh = {for (final o in result.items) o.id};
      state = state.copyWith(
        orders: [
          ...result.items,
          ...state.orders.where((o) => !fresh.contains(o.id)),
        ],
        clearFailure: true,
      );
    } catch (_) {
      // Silent on purpose: the next tick retries.
    } finally {
      _scheduleNextPoll();
    }
  }

  /// Re-fetches page 1 on a delay, unconditionally — this is what makes a
  /// just-placed order (or an in-flight status change, e.g. a delivery
  /// partner accepting it) show up here without the user pulling to
  /// refresh. Gating this on "any order still active" would miss a brand
  /// new order arriving after the list was last fetched empty/all-settled.
  void _scheduleNextPoll() {
    _pollTimer?.cancel();
    if (_disposed) return;
    _pollTimer = Timer(AppConstants.orderPollInterval, _poll);
  }

  Future<void> loadNextPage() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoading) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final nextPage = state.page + 1;
      final result = await ref
          .read(orderRepositoryProvider)
          .getOrders(page: nextPage);
      state = state.copyWith(
        // A new order shifts every page by one, so skip ids already on screen.
        orders: [
          ...state.orders,
          ...result.items.where((o) => !state.orders.any((s) => s.id == o.id)),
        ],
        isLoadingMore: false,
        page: nextPage,
        hasMore: result.meta.hasMore,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingMore: false,
        failure: Failure.fromException(e),
      );
    }
  }

  Future<void> refresh() => loadFirstPage();
}

final orderListProvider = NotifierProvider<OrderListNotifier, OrderListState>(
  OrderListNotifier.new,
);
