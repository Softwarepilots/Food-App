import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../data/models/order_model.dart';
import '../providers/order_list_provider.dart';
import 'prep_time_picker.dart';

/// Button text for the owner's next step on an order.
String nextStepActionLabel(OrderStatus next) {
  switch (next) {
    case OrderStatus.accepted:
      return 'Accept order';
    case OrderStatus.preparing:
      return 'Start preparing';
    case OrderStatus.readyForPickup:
      return 'Mark ready for pickup';
    case OrderStatus.placed:
    case OrderStatus.outForDelivery:
    case OrderStatus.delivered:
    case OrderStatus.cancelled:
      return next.label;
  }
}

/// The owner may still turn an order down until the kitchen starts on it (same rule as
/// the order card and the backend's transitions).
bool canRejectOrder(OrderStatus status) =>
    status == OrderStatus.placed || status == OrderStatus.accepted;

/// One path for every "move this order on" button (Order Details, the New Order Request):
/// accepting asks for the prep time first, rejecting asks for confirmation, then
/// `advanceStatus` (#30). Errors (e.g. a 409 because the customer cancelled first) show
/// in a SnackBar. Returns true when the status changed.
Future<bool> runOrderAction(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  OrderStatus status,
) async {
  int? prepTimeMinutes;
  if (status == OrderStatus.accepted) {
    prepTimeMinutes = await showPrepTimePicker(context);
    if (prepTimeMinutes == null) return false; // owner backed out of the picker
  } else if (status == OrderStatus.cancelled) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject this order?'),
        content: const Text(
          'The customer is told the restaurant could not take it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
  }
  if (!context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref
        .read(orderListProvider.notifier)
        .advanceStatus(orderId, status, prepTimeMinutes: prepTimeMinutes);
    return true;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(Failure.fromException(e).message)),
    );
    return false;
  }
}
