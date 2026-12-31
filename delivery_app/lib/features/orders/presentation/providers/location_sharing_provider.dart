import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/error/failure.dart';
import '../../data/datasources/device_location_datasource.dart';
import '../../data/models/order_model.dart';
import 'available_orders_provider.dart';
import 'my_deliveries_provider.dart';

final deviceLocationDataSourceProvider = Provider<DeviceLocationDataSource>(
  (ref) => const DeviceLocationDataSource(),
);

class LocationSharingState extends Equatable {
  /// The delivery whose customer is watching; null when nothing is out for delivery.
  final String? orderId;
  final bool isSharing;
  final Position? lastPosition;
  final DateTime? lastSharedAt;
  final Failure? failure;

  const LocationSharingState({
    this.orderId,
    this.isSharing = false,
    this.lastPosition,
    this.lastSharedAt,
    this.failure,
  });

  /// Permission or location services are off: the map shows a button to fix it.
  bool get needsPermission =>
      failure?.code == 'location_denied' || failure?.code == 'location_disabled';

  LocationSharingState copyWith({
    bool? isSharing,
    Position? lastPosition,
    DateTime? lastSharedAt,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return LocationSharingState(
      orderId: orderId,
      isSharing: isSharing ?? this.isSharing,
      lastPosition: lastPosition ?? this.lastPosition,
      lastSharedAt: lastSharedAt ?? this.lastSharedAt,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [orderId, isSharing, lastPosition, lastSharedAt, failure];
}

/// Shares the rider's GPS (#70) from accepting an order until it's delivered, while the app is
/// open: the customer's map once picked up, and before that the server's check that the Pilot
/// set off (0017: no movement for 10 minutes hands the order to a nearby Pilot). Kept alive by [MainShell], so it doesn't depend on which tab is on screen.
/// Starts and stops itself from [myDeliveriesProvider]: accepting an order starts it,
/// delivering (or an admin cancelling) stops it.
class LocationSharingNotifier extends Notifier<LocationSharingState> {
  StreamSubscription<Position>? _subscription;
  Position? _pending;
  DateTime? _lastSentAt;
  bool _sending = false;

  @override
  LocationSharingState build() {
    final myDeliveries = ref.watch(myDeliveriesProvider);
    // A saved list may be out of date: share only once the server has confirmed the order.
    final deliveries = myDeliveries.fromCache ? const <OrderModel>[] : myDeliveries.orders;
    final OrderModel? active =
        deliveries.where((o) => o.status == OrderStatus.outForDelivery).firstOrNull ??
        deliveries.where((o) => o.status == OrderStatus.readyForPickup).firstOrNull;
    ref.onDispose(_stop);
    if (active == null) return const LocationSharingState();
    Future.microtask(start);
    return LocationSharingState(orderId: active.id);
  }

  /// Asks for permission (once) and starts listening. Also the map's "Allow location" retry.
  Future<void> start() async {
    if (state.orderId == null || _subscription != null) return;
    final device = ref.read(deviceLocationDataSourceProvider);
    try {
      await device.ensurePermission();
    } catch (e) {
      state = state.copyWith(isSharing: false, failure: Failure.fromException(e));
      return;
    }
    state = state.copyWith(isSharing: true, clearFailure: true);
    _subscription = device.positions().listen(
      _onPosition,
      onError: (Object e) => state = state.copyWith(isSharing: false, failure: Failure.fromException(e)),
    );
  }

  Future<bool> openSettings() => ref.read(deviceLocationDataSourceProvider).openSettings();

  /// Sends at most one point per [AppConstants.locationShareInterval]; in between, only the
  /// newest point is kept, so the customer always gets the latest position.
  void _onPosition(Position position) {
    _pending = position;
    state = state.copyWith(lastPosition: position);
    final last = _lastSentAt;
    if (last == null || DateTime.now().difference(last) >= AppConstants.locationShareInterval) {
      unawaited(_flush());
    }
  }

  Future<void> _flush() async {
    final position = _pending;
    if (position == null || _sending) return;
    _sending = true;
    _pending = null;
    _lastSentAt = DateTime.now();
    try {
      await ref.read(deliveryOrderRemoteDataSourceProvider).shareLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        heading: position.heading,
      );
      state = state.copyWith(lastSharedAt: DateTime.now(), clearFailure: true);
    } on ServerException catch (e) {
      if (e.code == 'conflict') {
        // The delivery ended elsewhere (e.g. an admin cancelled it): stop and reload the list.
        _stop();
        unawaited(ref.read(myDeliveriesProvider.notifier).refresh());
        return;
      }
      state = state.copyWith(failure: Failure.fromException(e));
    } catch (e) {
      // Network blips: keep listening, the next point retries.
      state = state.copyWith(failure: Failure.fromException(e));
    } finally {
      _sending = false;
    }
  }

  void _stop() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _pending = null;
  }
}

final locationSharingProvider = NotifierProvider<LocationSharingNotifier, LocationSharingState>(
  LocationSharingNotifier.new,
);

/// The Pilot's position for New Order's map and "N mins away". Null when there's no
/// permission, no fix within a few seconds or a fake-GPS point: the screen then shows the
/// restaurant alone, never blocks the request.
final pilotPositionProvider = FutureProvider.autoDispose<Position?>((ref) async {
  try {
    return await ref
        .read(deviceLocationDataSourceProvider)
        .currentFix(timeout: const Duration(seconds: 8));
  } catch (_) {
    return null;
  }
});
