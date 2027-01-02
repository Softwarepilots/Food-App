import 'package:flutter/material.dart';

import 'pilot_card_decoration.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../data/models/order_model.dart';

/// "Order #GD123456" chip at the top of Order Details.
class OrderNumberChip extends StatelessWidget {
  final String orderNumber;

  const OrderNumberChip({super.key, required this.orderNumber});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.chipBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Text('Order #$orderNumber', style: AppTextStyles.labelLarge),
      ),
    );
  }
}

/// Restaurant photo and name, plus the restaurant-to-customer distance when #71 gave
/// both pins (straight line, display-only).
class RestaurantSummaryCard extends StatelessWidget {
  final OrderModel order;
  final double? distanceKm;

  const RestaurantSummaryCard({
    super.key,
    required this.order,
    this.distanceKm,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: pilotCardDecoration(),
      child: Row(
        children: [
          AppNetworkImage(
            url: order.restaurantImageUrl,
            width: 84,
            height: 70,
            borderRadius: BorderRadius.circular(12),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(order.restaurantName, style: AppTextStyles.titleMedium),
                Text(
                  '${order.items.length} item${order.items.length == 1 ? '' : 's'} · ${order.status.label}',
                  style: AppTextStyles.caption,
                ),
                if (distanceKm != null)
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 16,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        Formatters.distanceKm(distanceKm!),
                        style: AppTextStyles.labelLarge,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Customer name and drop address, with Copy, Call (when the phone is known) and Chat.
class CustomerAddressCard extends StatelessWidget {
  final OrderModel order;
  final VoidCallback onCopy;
  final VoidCallback? onCall;
  final VoidCallback onChat;

  const CustomerAddressCard({
    super.key,
    required this.order,
    required this.onCopy,
    required this.onCall,
    required this.onChat,
  });

  @override
  Widget build(BuildContext context) {
    final hideAddress = order.awaitingPickup;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: pilotCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.home_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Customer Address', style: AppTextStyles.labelLarge),
                    if (order.customerName.isNotEmpty)
                      Text(order.customerName, style: AppTextStyles.bodyMedium),
                    Text(
                      // The drop shows once the food is picked up: restaurant first.
                      hideAddress
                          ? 'Shown after you pick up the order'
                          : order.deliveryAddressText.isEmpty
                          ? 'No address given'
                          : order.deliveryAddressText,
                      style: AppTextStyles.bodySmall,
                    ),
                  ],
                ),
              ),
              if (!hideAddress && order.deliveryAddressText.isNotEmpty)
                OutlinedButton(
                  onPressed: onCopy,
                  // The theme's full-width minimumSize would take the whole
                  // Row and squeeze the address into a one-letter column.
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.border),
                  ),
                  child: const Text('Copy'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (onCall != null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onCall,
                    icon: const Icon(Icons.call_rounded),
                    label: const Text('Call'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onChat,
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const Text('Chat'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Trip pay (what the Pilot earns) and what to collect. Orders carry no tip, so
/// there's no tip card.
class OrderMoneyRow extends StatelessWidget {
  final OrderModel order;

  const OrderMoneyRow({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final cod = order.paymentMethod == 'cod';
    return Row(
      children: [
        Expanded(
          child: _MoneyCard(
            label: 'Trip pay',
            value: Formatters.currency(order.tripPay),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MoneyCard(
            label: cod ? 'Collect (cash)' : 'Payment',
            value: cod ? Formatters.currency(order.totalAmount) : 'Paid online',
          ),
        ),
      ],
    );
  }
}

class _MoneyCard extends StatelessWidget {
  final String label;
  final String value;

  const _MoneyCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: pilotCardDecoration(),
      child: Column(
        children: [
          Text(label, style: AppTextStyles.caption),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTextStyles.titleLarge.copyWith(
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The order's dishes, so the Pilot can check the bag at pickup.
class OrderItemsCard extends StatelessWidget {
  final List<OrderItemModel> items;

  const OrderItemsCard({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: pilotCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Items', style: AppTextStyles.labelLarge),
          const SizedBox(height: 6),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${item.quantity}x ${item.foodName}${item.variantName != null ? ' (${item.variantName})' : ''}',
                style: AppTextStyles.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

/// Shown in place of "Start Delivery" once the order is finished.
class OrderFinishedBanner extends StatelessWidget {
  final OrderModel order;

  const OrderFinishedBanner({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final delivered = order.status == OrderStatus.delivered;
    final color = delivered ? AppColors.success : AppColors.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            delivered ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: color,
          ),
          const SizedBox(width: 8),
          Text(
            order.status.label,
            style: AppTextStyles.titleMedium.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
