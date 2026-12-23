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
/// session (not autoDispose) so declined orders stay declined while the app is open;
/// the server has no "decline", so a restart may show them once more.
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
