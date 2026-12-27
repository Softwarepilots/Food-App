import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/order_model.dart';
import '../providers/order_list_provider.dart';
import 'accept_countdown.dart';
import 'order_actions.dart';
import 'order_status_badge.dart';

/// Shows the New Order Request full screen over everything (root navigator, so it also
/// covers pushed pages). Resolves to true when the owner accepted the order.
Future<bool> showNewOrderRequest(BuildContext context, OrderModel order) async {
  final accepted = await Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => NewOrderRequestSheet(order: order),
    ),
  );
  return accepted ?? false;
}

/// New Order Request: order no., customer, address, items, note and total, with Decline
/// (reject, #30 → cancelled) and Accept (prep-time picker, #30 → accepted). Watches the
/// polled list so an order the customer cancels (or the backend auto-expires) meanwhile
/// shows as such instead of offering buttons that would 409.
class NewOrderRequestSheet extends ConsumerStatefulWidget {
  final OrderModel order;

  const NewOrderRequestSheet({super.key, required this.order});

  @override
  ConsumerState<NewOrderRequestSheet> createState() =>
      _NewOrderRequestSheetState();
}

class _NewOrderRequestSheetState extends ConsumerState<NewOrderRequestSheet> {
  OrderStatus? _running;

  Future<void> _run(OrderStatus status) async {
    setState(() => _running = status);
    final done = await runOrderAction(context, ref, widget.order.id, status);
    if (!mounted) return;
    if (done) {
      Navigator.of(context).pop(status == OrderStatus.accepted);
      return;
    }
    setState(() => _running = null);
  }

  @override
  Widget build(BuildContext context) {
    final latest = ref.watch(
      orderListProvider.select(
        (s) => s.orders.where((o) => o.id == widget.order.id).firstOrNull,
      ),
    );
    final order = latest ?? widget.order;
    final stillWaiting = order.status == OrderStatus.placed;

    // Accept / Decline / Later are explicit; a stray back swipe shouldn't hide a new order.
    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: Column(
            children: [
              _Banner(orderNumber: order.orderNumber),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  children: [
                    if (order.customerName.isNotEmpty)
                      _Line(
                        icon: Icons.person_rounded,
                        label: 'Customer',
                        value: order.customerName,
                      ),
                    if (order.deliveryAddressText.isNotEmpty)
                      _Line(
                        icon: Icons.location_on_rounded,
                        label: 'Delivery Address',
                        value: order.deliveryAddressText,
                      ),
                    _Line(
                      icon: Icons.restaurant_menu_rounded,
                      label: 'Items',
                      value: order.items
                          .map((i) => '${i.quantity} x ${i.foodName}')
                          .join('\n'),
                    ),
                    if (order.notes != null && order.notes!.isNotEmpty)
                      _Line(
                        icon: Icons.sticky_note_2_rounded,
                        label: 'Customer note',
                        value: order.notes!,
                      ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: orderCardDecoration(),
                      child: Column(
                        children: [
                          Text('Order Total', style: AppTextStyles.bodyMedium),
                          Text(
                            Formatters.currency(order.totalAmount),
                            style: AppTextStyles.headlineLarge,
                          ),
                          Text(
                            order.paymentMethod == 'cod'
                                ? 'Cash on delivery'
                                : 'Paid online',
                            style: AppTextStyles.caption,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: stillWaiting
                      ? _buildActions(order)
                      : _buildGone(order),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActions(OrderModel order) {
    final busy = _running != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: busy ? null : () => _run(OrderStatus.cancelled),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.error,
                ),
                icon: const Icon(Icons.close_rounded),
                label: const Text('Decline'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              // ElevatedButton.icon (not AppButton) so the label shrinks instead of
              // overflowing on narrow phones; the spinner takes the icon's place.
              child: ElevatedButton.icon(
                onPressed: busy ? null : () => _run(OrderStatus.accepted),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                ),
                icon: _running == OrderStatus.accepted
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.surface,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: const Text('Accept'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (order.acceptDeadline != null)
              AcceptCountdown(deadline: order.acceptDeadline!),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(false),
              child: const Text('Decide later'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGone(OrderModel order) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'This order is now: ${order.status.label}',
          style: AppTextStyles.titleMedium,
        ),
        const SizedBox(height: 10),
        AppButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}

/// Maroon-to-gold top of the screen: bell, "New Order!" and the order number pill. Runs
/// under the status bar, so it pads itself by the top inset.
class _Banner extends StatelessWidget {
  final String orderNumber;

  const _Banner({required this.orderNumber});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.paddingOf(context).top + 24,
        20,
        24,
      ),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primaryDeep, AppColors.primary],
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.notifications_active_rounded,
            color: AppColors.secondary,
            size: 44,
          ),
          const SizedBox(height: 4),
          Text(
            'New Order!',
            style: AppTextStyles.headlineLarge.copyWith(
              color: AppColors.surface,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.chipBackground,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.secondary),
            ),
            child: Text(
              'Order #$orderNumber',
              style: AppTextStyles.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _Line({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTextStyles.caption),
                Text(
                  value,
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
