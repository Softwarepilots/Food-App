import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../data/models/order_tracking_model.dart';
import 'order_repository_provider.dart';

/// C14 live map (#71). Polls every [AppConstants.trackingPollInterval] while the order is
/// out for delivery, so the rider's pin moves; stops once it's delivered or cancelled.
/// Auto-disposed with the Order Detail screen, which also cancels the timer.
class OrderTrackingNotifier extends AutoDisposeFamilyNotifier<AsyncValue<OrderTrackingModel>, String> {
  Timer? _pollTimer;

  @override
  AsyncValue<OrderTrackingModel> build(String arg) {
    ref.onDispose(() => _pollTimer?.cancel());
    Future.microtask(() => _fetch(arg));
    return const AsyncValue.loading();
  }

  Future<void> _fetch(String orderId) async {
    _pollTimer?.cancel();
    try {
      final tracking = await ref.read(orderRepositoryProvider).getTracking(orderId);
      state = AsyncValue.data(tracking);
      if (tracking.status != 'out_for_delivery') return; // nothing will move any more
    } catch (e, stackTrace) {
      // A failed poll keeps the last pins on screen; only the first load shows the error.
      if (state.valueOrNull == null) {
        state = AsyncValue.error(e, stackTrace);
        return;
      }
    }
    _pollTimer = Timer(AppConstants.trackingPollInterval, () => _fetch(orderId));
  }

  Future<void> refresh() => _fetch(arg);
}

final orderTrackingProvider =
    NotifierProvider.autoDispose.family<OrderTrackingNotifier, AsyncValue<OrderTrackingModel>, String>(
      OrderTrackingNotifier.new,
    );
