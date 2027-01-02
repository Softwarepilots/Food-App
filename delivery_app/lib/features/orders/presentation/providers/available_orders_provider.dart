import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/providers/order_sounds.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../profile/data/models/partner_profile_model.dart';
import '../../../profile/presentation/providers/partner_provider.dart';
import '../../data/datasources/delivery_order_remote_datasource.dart';
import '../../data/models/order_model.dart';
import 'location_sharing_provider.dart';
import 'my_deliveries_provider.dart';

final deliveryOrderRemoteDataSourceProvider =
    Provider<DeliveryOrderRemoteDataSource>((ref) {
      return DeliveryOrderRemoteDataSource(
        ref.watch(dioProvider),
        cache: ref.watch(apiCacheProvider),
      );
    });

class AvailableOrdersState extends Equatable {
  final List<OrderModel> orders;
  final bool isLoading;
  final Failure? failure;
  final bool isOnline;

  const AvailableOrdersState({
    this.orders = const [],
    this.isLoading = false,
    this.failure,
    this.isOnline = false,
  });

  AvailableOrdersState copyWith({
    List<OrderModel>? orders,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return AvailableOrdersState(
      orders: orders ?? this.orders,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
      isOnline: isOnline,
    );
  }

  @override
  List<Object?> get props => [orders, isLoading, failure, isOnline];
}

/// How many more orders the Pilot may take now: [AppConstants.pilotMaxOrders] when free, the
/// rest while every order held is still waiting at the restaurant (the server then lists only
/// that restaurant's orders), 0 once one is picked up or the Pilot is full.
int roomForOrders(List<OrderModel> mine) {
  final held = [
    for (final o in mine)
      if (o.status == OrderStatus.readyForPickup ||
          o.status == OrderStatus.outForDelivery)
        o,
  ];
  if (held.any((o) => o.status != OrderStatus.readyForPickup)) return 0;
  final room = AppConstants.pilotMaxOrders - held.length;
  return room < 0 ? 0 : room;
}

/// Polls the job board on an interval, but only while the Pilot can take an order: online,
/// or on a delivery with room for one more from the same restaurant (not picked up yet).
/// There's no point hitting the network (or showing a spinner) otherwise.
class AvailableOrdersNotifier extends Notifier<AvailableOrdersState> {
  Timer? _timer;
  Position? _fix;
  DateTime? _fixAt;

  /// Where the Pilot is, so the board shows nearby orders only (0017). A fix is reused for
  /// [AppConstants.jobBoardFixMaxAge]; no fix (GPS off, denied) falls back to every order.
  Future<Position?> _here() async {
    final at = _fixAt;
    if (_fix != null &&
        at != null &&
        DateTime.now().difference(at) < AppConstants.jobBoardFixMaxAge) {
      return _fix;
    }
    try {
      _fix = await ref
          .read(deviceLocationDataSourceProvider)
          .currentFix(timeout: AppConstants.jobBoardFixTimeout);
      _fixAt = DateTime.now();
    } catch (_) {
      // Keep the last fix, if any; the board still loads.
    }
    return _fix;
  }

  @override
  AvailableOrdersState build() {
    // Only the online flag: the profile now arrives twice (saved, then fresh), and that
    // mustn't restart the poll.
    final status = ref.watch(
      myPartnerProfileProvider.select((p) => p.valueOrNull?.status),
    );
    final hasRoom = ref.watch(
      myDeliveriesProvider.select((d) => roomForOrders(d.orders) > 0),
    );
    final isOnline =
        status == PartnerStatus.online ||
        (status == PartnerStatus.onDelivery && hasRoom);

    ref.onDispose(() => _timer?.cancel());

    if (!isOnline) {
      return const AvailableOrdersState(isOnline: false);
    }

    Future.microtask(refresh);
    _timer = Timer.periodic(
      AppConstants.availableOrdersPollInterval,
      (_) => refresh(),
    );
    return const AvailableOrdersState(isOnline: true, isLoading: true);
  }

  Future<void> refresh() async {
    if (!state.isOnline) return;
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final here = await _here();
      final result = await ref
          .read(deliveryOrderRemoteDataSourceProvider)
          .getAvailableOrders(lat: here?.latitude, lng: here?.longitude);
      state = state.copyWith(orders: result.items, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  /// Claims the order (#41) and returns it as the server now has it (out for delivery),
  /// so the caller can open Order Details without another fetch.
  Future<OrderModel> accept(String orderId) async {
    final OrderModel accepted;
    try {
      accepted = await ref
          .read(deliveryOrderRemoteDataSourceProvider)
          .acceptOrder(orderId);
    } catch (_) {
      // e.g. 409: another rider was faster. Reload so the card disappears.
      unawaited(refresh());
      rethrow;
    }
    playOrderSound(ref, orderId, OrderSound.accepted);
    // The server set this rider on_delivery: reload the profile so the board stops
    // polling and the Profile switch locks (N12).
    unawaited(ref.read(myPartnerProfileProvider.notifier).refresh());
    // Claimed orders drop off the job board immediately rather than waiting
    // for the next poll tick.
    state = state.copyWith(
      orders: [
        for (final order in state.orders)
          if (order.id != orderId) order,
      ],
    );
    // "My Deliveries" is a separate provider that only fetches on its own
    // load/pull-to-refresh — without this the newly accepted order wouldn't
    // show up there until the rider manually refreshes.
    await ref.read(myDeliveriesProvider.notifier).refresh();
    return accepted;
  }

  /// The Pilot denied the order (#127): it leaves the board and Home's Pending Orders count
  /// at once. A failure is ignored: a 404 means it's gone already, and the request's local
  /// decline still keeps it from popping up again this session.
  Future<void> decline(String orderId) async {
    state = state.copyWith(
      orders: [
        for (final order in state.orders)
          if (order.id != orderId) order,
      ],
    );
    try {
      await ref
          .read(deliveryOrderRemoteDataSourceProvider)
          .declineOrder(orderId);
    } catch (_) {
      // See above.
    }
  }
}

final availableOrdersProvider =
    NotifierProvider<AvailableOrdersNotifier, AvailableOrdersState>(
      AvailableOrdersNotifier.new,
    );
