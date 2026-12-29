import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/order_model.dart';
import 'accept_countdown.dart';
import 'order_status_badge.dart';
import 'rider_pickup_card.dart';

/// One Order History row: order no., status, total and time; taps through to Order
/// Details. Orders carry no dish photos, so the thumbnail is a status-tinted icon tile.
class OrderHistoryCard extends StatelessWidget {
  final OrderModel order;
  final VoidCallback onTap;

  const OrderHistoryCard({super.key, required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = orderStatusColor(order.status);
    final itemCount = order.items.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.all(12),
        decoration: orderCardDecoration(),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.restaurant_rounded, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '#${order.orderNumber}',
                          style: AppTextStyles.titleMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OrderStatusBadge(status: order.status),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${Formatters.currency(order.totalAmount)} · $itemCount item${itemCount == 1 ? '' : 's'}',
                    style: AppTextStyles.bodySmall,
                  ),
                  Text(
                    Formatters.dateTime(order.createdAt),
                    style: AppTextStyles.caption,
                  ),
                  if (order.awaitingRiderPickup) ...[
                    const SizedBox(height: 4),
                    RiderPickupLine(order: order),
                  ],
                  if (order.status == OrderStatus.placed &&
                      order.acceptDeadline != null) ...[
                    const SizedBox(height: 4),
                    AcceptCountdown(deadline: order.acceptDeadline!),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
