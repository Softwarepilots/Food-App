import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/order_model.dart';

class NewOrderAlertState extends Equatable {
  /// `placed` orders the owner has already been shown (or that were already waiting when
  /// the app opened), so a poll that still lists them doesn't pop the request again.
  final Set<String> seenIds;

  /// The request on screen right now; only one is shown at a time.
  final String? showingId;

  /// False until the first successful poll, which only records what was already there.
  final bool isPrimed;

  const NewOrderAlertState({
    this.seenIds = const {},
    this.showingId,
    this.isPrimed = false,
  });

  NewOrderAlertState copyWith({
    Set<String>? seenIds,
    String? showingId,
    bool? isPrimed,
    bool clearShowing = false,
  }) {
    return NewOrderAlertState(
      seenIds: seenIds ?? this.seenIds,
      showingId: clearShowing ? null : (showingId ?? this.showingId),
      isPrimed: isPrimed ?? this.isPrimed,
    );
  }

  @override
  List<Object?> get props => [seenIds, showingId, isPrimed];
}

/// Decides which newly `placed` order (#29 poll) pops up as a New Order Request. Mirrors
/// the order list's alert sound: orders already waiting at app start don't pop (they are
/// under Orders → New), only ones that arrive while the app is open. Not autoDispose, so an
/// order shown once stays "seen" for the whole session.
class NewOrderAlertNotifier extends Notifier<NewOrderAlertState> {
  @override
  NewOrderAlertState build() => const NewOrderAlertState();

  /// The first unseen `placed` order in [orders], or null (first poll, nothing new, or a
  /// request already on screen). Marks it seen and showing, so the caller shows it once.
  /// Call only with the result of a successful poll.
  OrderModel? takeNext(List<OrderModel> orders) {
    final placed = orders.where((o) => o.status == OrderStatus.placed);
    if (!state.isPrimed) {
      state = state.copyWith(
        isPrimed: true,
        seenIds: {...state.seenIds, ...placed.map((o) => o.id)},
      );
      return null;
    }
    if (state.showingId != null) return null;
    for (final order in placed) {
      if (state.seenIds.contains(order.id)) continue;
      state = state.copyWith(
        seenIds: {...state.seenIds, order.id},
        showingId: order.id,
      );
      return order;
    }
    return null;
  }

  /// The request closed, whichever way; the next new order may pop up now.
  void closed(String orderId) {
    if (state.showingId == orderId) state = state.copyWith(clearShowing: true);
  }
}

final newOrderAlertProvider =
    NotifierProvider<NewOrderAlertNotifier, NewOrderAlertState>(
      NewOrderAlertNotifier.new,
    );
