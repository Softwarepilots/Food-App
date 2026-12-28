import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/providers/order_sounds.dart';
import '../../data/models/order_model.dart';
import 'order_list_provider.dart';
import 'order_repository_provider.dart';
import 'payment_provider.dart';

/// Polls the order detail endpoint every [AppConstants.orderPollInterval]
/// while the order is still active (not delivered/cancelled), so the
/// tracking screen reflects status changes without the user refreshing.
class OrderDetailNotifier
    extends FamilyNotifier<AsyncValue<OrderModel>, String> {
  Timer? _pollTimer;

  @override
  AsyncValue<OrderModel> build(String arg) {
    ref.onDispose(() => _pollTimer?.cancel());
    // After build: _fetch reads [state], which doesn't exist until build has returned.
    Future.microtask(() => _fetch(arg));
    return const AsyncValue.loading();
  }

  Future<void> _fetch(String orderId) async {
    try {
      final previous = state.valueOrNull;
      final order = await ref
          .read(orderRepositoryProvider)
          .getOrderDetail(orderId);
      state = AsyncValue.data(order);
      if (previous != null) playOrderSound(ref, previous.status, order);
      _pollTimer?.cancel();
      if (order.status.isActive) {
        _pollTimer = Timer(
          AppConstants.orderPollInterval,
          () => _fetch(orderId),
        );
      }
    } catch (e, stackTrace) {
      final cached = state.valueOrNull;
      if (cached == null) {
        state = AsyncValue.error(
          e,
          stackTrace,
        ); // first load: ErrorView with Retry
      } else if (cached.status.isActive) {
        // A failed poll keeps the order on screen and tries again (N23).
        _pollTimer?.cancel();
        _pollTimer = Timer(
          AppConstants.orderPollInterval,
          () => _fetch(orderId),
        );
      }
    }
  }

  Future<void> refresh() => _fetch(arg);

  Future<void> cancelOrder({String? reason}) async {
    final OrderModel cancelled;
    try {
      cancelled = await ref
          .read(orderRepositoryProvider)
          .cancelOrder(arg, reason: reason);
    } catch (_) {
      // e.g. 409: the restaurant already started preparing. Reload so the screen shows the
      // real status; the caller still shows the error.
      unawaited(_fetch(arg));
      rethrow;
    }
    _pollTimer?.cancel();
    state = AsyncValue.data(cancelled);
    unawaited(
      // The customer's own cancel: once, not the 30 s ring.
      ref
          .read(orderSoundsProvider)
          .play(cancelled.id, OrderSound.cancelled, ring: false),
    );
    ref.invalidate(
      orderListProvider,
    ); // My Orders shows the new status straight away
  }

  /// #28, then reloads the order so it carries the saved review: C14 swaps the form for
  /// "Your rating", and My Orders stops offering "Rate order".
  Future<void> submitReview({
    required int rating,
    String? comment,
    int? deliveryRating,
  }) async {
    await ref
        .read(orderRepositoryProvider)
        .submitReview(
          arg,
          rating: rating,
          comment: comment,
          deliveryRating: deliveryRating,
        );
    await _fetch(arg);
    ref.invalidate(orderListProvider);
  }

  /// "Complete Payment" / "Retry Payment" for an online order that's still unpaid. Reloads
  /// the order afterwards either way, so the screen reflects whatever the server now has
  /// (including a webhook that confirmed it while Checkout was open).
  Future<PaymentAttemptResult> retryPayment() async {
    final order = state.valueOrNull;
    if (order == null) throw StateError('No order loaded yet.');
    final result = await ref
        .read(paymentOrchestratorProvider)
        .payForOrder(order);
    await _fetch(arg);
    return result;
  }
}

/// Plays the accepted sound when a poll first sees the restaurant take the order (it may
/// already be preparing by then) and the cancelled sound when it turns cancelled.
void playOrderSound(Ref ref, OrderStatus before, OrderModel order) {
  final after = order.status;
  if (before == after) return;
  final OrderSound? sound;
  if (after == OrderStatus.cancelled) {
    sound = OrderSound.cancelled;
  } else if (before == OrderStatus.placed) {
    sound = OrderSound.accepted;
  } else {
    sound = null;
  }
  if (sound != null)
    unawaited(ref.read(orderSoundsProvider).play(order.id, sound));
}

final orderDetailProvider =
    NotifierProvider.family<
      OrderDetailNotifier,
      AsyncValue<OrderModel>,
      String
    >(OrderDetailNotifier.new);
