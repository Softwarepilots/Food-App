import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/order_model.dart';

class NewOrderAlertState extends Equatable {
  /// Orders the Pilot has already been shown (popped up or opened from the board), so a
  /// poll that still lists them doesn't bring the request back.
  final Set<String> shownIds;

  /// Orders the Pilot turned down. Kept apart from [shownIds] so the board can tell them apart.
  final Set<String> declinedIds;

  /// The request on screen right now; only one is shown at a time.
  final String? showingId;

  const NewOrderAlertState({
    this.shownIds = const {},
    this.declinedIds = const {},
    this.showingId,
  });

  NewOrderAlertState copyWith({
    Set<String>? shownIds,
    Set<String>? declinedIds,
    String? showingId,
    bool clearShowing = false,
  }) {
    return NewOrderAlertState(
      shownIds: shownIds ?? this.shownIds,
      declinedIds: declinedIds ?? this.declinedIds,
      showingId: clearShowing ? null : (showingId ?? this.showingId),
    );
  }

  @override
  List<Object?> get props => [shownIds, declinedIds, showingId];
}

/// Decides which open order (#40) pops up as a New Order Request. Lives for the whole
/// session (not autoDispose) so declined orders stay declined while the app is open. A
/// decline is also sent to the server (#127), which then stops listing the order for this
/// Pilot, so it stays declined after a restart too.
class NewOrderAlertNotifier extends Notifier<NewOrderAlertState> {
  @override
  NewOrderAlertState build() => const NewOrderAlertState();

  /// The first order in [orders] the Pilot hasn't seen or declined, or null when a request
  /// is already on screen. Marks it shown and showing, so the caller pushes it exactly once.
  OrderModel? takeNext(List<OrderModel> orders) {
    if (state.showingId != null) return null;
    for (final order in orders) {
      if (state.shownIds.contains(order.id) ||
          state.declinedIds.contains(order.id))
        continue;
      opened(order.id);
      return order;
    }
    return null;
  }

  /// Like [takeNext], but also gathers the Pilot's other unseen open orders from the same
  /// restaurant, up to [room] in all, so they pop up together as "New Orders (2 Orders)".
  List<OrderModel> takeNextGroup(List<OrderModel> orders, {required int room}) {
    final first = takeNext(orders);
    if (first == null) return const [];
    final group = [first];
    for (final order in orders) {
      if (group.length >= room) break;
      if (order.id == first.id ||
          order.restaurantId != first.restaurantId ||
          state.shownIds.contains(order.id) ||
          state.declinedIds.contains(order.id)) {
        continue;
      }
      group.add(order);
    }
    state = state.copyWith(
      shownIds: {...state.shownIds, for (final o in group) o.id},
    );
    return group;
  }

  /// A request screen opened (from an alert or from the board).
  void opened(String orderId) {
    state = state.copyWith(
      shownIds: {...state.shownIds, orderId},
      showingId: orderId,
    );
  }

  /// The request screen closed, whichever way; the next new order may pop up now.
  void closed(String orderId) {
    if (state.showingId == orderId) state = state.copyWith(clearShowing: true);
  }

  void decline(String orderId) {
    state = state.copyWith(
      shownIds: {...state.shownIds, orderId},
      declinedIds: {...state.declinedIds, orderId},
    );
  }
}

final newOrderAlertProvider =
    NotifierProvider<NewOrderAlertNotifier, NewOrderAlertState>(
      NewOrderAlertNotifier.new,
    );
