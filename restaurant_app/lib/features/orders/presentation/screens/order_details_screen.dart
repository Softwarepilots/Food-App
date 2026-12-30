import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../data/models/order_model.dart';
import '../providers/order_list_provider.dart';
import '../widgets/order_actions.dart';
import '../widgets/order_details_sections.dart';
import '../widgets/order_payout_card.dart';
import '../widgets/order_status_badge.dart';
import '../widgets/order_support_card.dart';
import '../widgets/rider_pickup_card.dart';

/// Order Details. [order] is the copy the list or the New Order popup pushed; the screen
/// prefers the polled copy (#29) with the same id so a status change made elsewhere (the
/// customer cancelling, the rider picking up) shows here too.
class OrderDetailsScreen extends ConsumerStatefulWidget {
  const OrderDetailsScreen({super.key, required this.order});

  final OrderModel order;

  @override
  ConsumerState<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends ConsumerState<OrderDetailsScreen> {
  OrderStatus? _running;

  Future<void> _run(OrderStatus status) async {
    setState(() => _running = status);
    await runOrderAction(context, ref, widget.order.id, status);
    if (mounted) setState(() => _running = null);
  }

  @override
  Widget build(BuildContext context) {
    final latest = ref.watch(
      orderListProvider.select(
        (s) => s.orders.where((o) => o.id == widget.order.id).firstOrNull,
      ),
    );
    final order = latest ?? widget.order;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PartnerAppBar(title: 'Order Details'),
      body: RefreshIndicator(
        onRefresh: () => ref.read(orderListProvider.notifier).refresh(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            OrderStatusHeader(order: order),
            const SizedBox(height: 14),
            if (order.awaitingRiderPickup) ...[
              RiderPickupCard(order: order),
              const SizedBox(height: 14),
            ],
            OrderSectionCard(
              title: 'Customer Details',
              icon: Icons.person_rounded,
              children: [
                if (order.customerName.isNotEmpty)
                  OrderInfoLine(
                    icon: Icons.badge_outlined,
                    text: order.customerName,
                  ),
                if (order.customerPhone.isNotEmpty)
                  OrderInfoLine(
                    icon: Icons.call_outlined,
                    text: order.customerPhone,
                  ),
                OrderInfoLine(
                  icon: Icons.location_on_outlined,
                  text: order.deliveryAddressText.isEmpty
                      ? 'No address given'
                      : order.deliveryAddressText,
                ),
                if (order.notes != null && order.notes!.isNotEmpty)
                  OrderInfoLine(
                    icon: Icons.sticky_note_2_outlined,
                    text: 'Note: ${order.notes}',
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
            if (!order.status.isActive) ...[
              const SizedBox(height: 14),
              const OrderSupportCard(),
            ],
            const SizedBox(height: 14),
            OrderSectionCard(
              title: 'Order Items',
              icon: Icons.restaurant_menu_rounded,
              children: [
                for (final item in order.items) OrderItemLine(item: item),
                const Divider(height: 20, color: AppColors.divider),
                OrderBillSummary(order: order),
              ],
            ),
            if (order.restaurantPayout != null) ...[
              const SizedBox(height: 14),
              OrderPayoutCard(order: order),
            ],
          ],
        ),
      ),
      bottomNavigationBar: _ActionBar(
        order: order,
        running: _running,
        onRun: _run,
      ),
    );
  }
}

/// The owner's next step(s) for this order, or a note on who has it now.
class _ActionBar extends StatelessWidget {
  final OrderModel order;
  final OrderStatus? running;
  final ValueChanged<OrderStatus> onRun;

  const _ActionBar({
    required this.order,
    required this.running,
    required this.onRun,
  });

  String? get _waitingNote {
    switch (order.status) {
      case OrderStatus.readyForPickup:
        if (order.awaitingRiderPickup) {
          return order.riderArrivedAt == null
              ? '${order.riderLabel} is coming for it. Keep the pickup code ready.'
              : 'Give the food and the pickup code to ${order.riderLabel}.';
        }
        return 'Packed. Waiting for a Garuda Pilot to pick it up.';
      case OrderStatus.outForDelivery:
        return order.riderName == null
            ? 'On the way to the customer.'
            : 'Picked up by ${order.riderLabel}. On the way to the customer.';
      case OrderStatus.delivered:
      case OrderStatus.cancelled:
      case OrderStatus.placed:
      case OrderStatus.accepted:
      case OrderStatus.preparing:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final next = order.status.nextStep;
    final canReject = canRejectOrder(order.status);
    final note = _waitingNote;
    if (next == null && !canReject && note == null) {
      return const SizedBox.shrink();
    }
    final busy = running != null;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: note != null
            ? Container(
                padding: const EdgeInsets.all(14),
                decoration: orderCardDecoration(),
                child: Row(
                  children: [
                    Icon(
                      Icons.two_wheeler_rounded,
                      color: orderStatusColor(order.status),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(note, style: AppTextStyles.bodyMedium),
                    ),
                  ],
                ),
              )
            // Stacked, full width: "Mark ready for pickup" doesn't fit half a phone.
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (next != null)
                    AppButton(
                      label: nextStepActionLabel(next),
                      isLoading: running == next,
                      onPressed: busy ? null : () => onRun(next),
                    ),
                  if (canReject && next != null) const SizedBox(height: 8),
                  if (canReject)
                    AppButton(
                      label: 'Reject order',
                      variant: AppButtonVariant.outlined,
                      // No spinner: AppButton's is white, invisible on an outlined button.
                      onPressed: busy
                          ? null
                          : () => onRun(OrderStatus.cancelled),
                    ),
                ],
              ),
      ),
    );
  }
}
