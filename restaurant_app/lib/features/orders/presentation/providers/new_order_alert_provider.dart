import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../../settings/presentation/providers/partner_settings_provider.dart';
import '../../data/models/order_model.dart';
import 'order_list_provider.dart';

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

  /// Settings → Auto Accept Orders: when on, accepts [order] (#30) with the restaurant's
  /// usual prep time and returns true, instead of the caller popping the request. Returns
  /// false when the setting is off (or can't be read). Throws when the accept fails (e.g.
  /// the customer cancelled first); the order then stays under Orders → New.
  /// Only runs while the app is open: it is driven by the in-app order poll.
  Future<bool> autoAcceptIfEnabled(OrderModel order) async {
    final bool enabled;
    try {
      enabled = (await ref.read(
        partnerSettingsProvider.future,
      )).autoAcceptOrders;
    } catch (_) {
      return false; // unreadable keychain: fall back to asking the owner
    }
    if (!enabled) return false;
    final prepMinutes =
        ref.read(myRestaurantProvider).valueOrNull?.avgPrepTimeMinutes ??
        AppConstants.defaultPrepTimeMinutes;
    await ref
        .read(orderListProvider.notifier)
        .advanceStatus(
          order.id,
          OrderStatus.accepted,
          prepTimeMinutes: prepMinutes,
        );
    return true;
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
