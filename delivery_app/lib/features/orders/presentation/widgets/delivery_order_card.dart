import 'package:flutter/material.dart';
import 'pilot_card_decoration.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../data/models/order_model.dart';

Future<void> _callCustomer(String phone) async {
  final uri = Uri(scheme: 'tel', path: phone);
  await launchUrl(uri);
}

/// Renders one order's restaurant/customer/item summary, with an optional
/// trailing action button — "Accept" on the job board, "Mark delivered" on
/// an active delivery, or nothing at all for history/read-only rows.
/// Tapping the card ([onTap]) opens the order's own page.
class DeliveryOrderCard extends StatelessWidget {
  final OrderModel order;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isUpdating;
  final bool showCustomerInfo;
  final VoidCallback? onTap;

  /// Opens the D10 map; shown only for an active delivery.
  final VoidCallback? onShowMap;

  /// Opens the chat with the customer (#75); shown on My Deliveries.
  final VoidCallback? onChat;

  const DeliveryOrderCard({
    super.key,
    required this.order,
    this.actionLabel,
    this.onAction,
    this.isUpdating = false,
    this.showCustomerInfo = false,
    this.onTap,
    this.onShowMap,
    this.onChat,
  });

  Color get _statusColor {
    if (order.status == OrderStatus.cancelled) return AppColors.error;
    if (order.status == OrderStatus.delivered) return AppColors.success;
    return AppColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: pilotCardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppNetworkImage(
                  url: order.restaurantImageUrl,
                  width: 64,
                  height: 56,
                  borderRadius: BorderRadius.circular(12),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.restaurantName,
                        style: AppTextStyles.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '#${order.orderNumber} · ${Formatters.relative(order.createdAt)}',
                        style: AppTextStyles.caption,
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          order.status.label,
                          style: AppTextStyles.caption.copyWith(
                            color: _statusColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      Formatters.currency(order.deliveryFee),
                      style: AppTextStyles.titleLarge.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    Text('Delivery fee', style: AppTextStyles.caption),
                  ],
                ),
              ],
            ),
            if (showCustomerInfo &&
                (order.customerName.isNotEmpty ||
                    order.customerPhone.isNotEmpty)) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [
                        order.customerName,
                        order.customerPhone,
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: AppTextStyles.bodySmall,
                    ),
                  ),
                  if (order.customerPhone.isNotEmpty)
                    IconButton(
                      onPressed: () => _callCustomer(order.customerPhone),
                      icon: const Icon(
                        Icons.call,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      tooltip: 'Call customer',
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            if (order.deliveryAddressText.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    size: 16,
                    color: AppColors.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      order.deliveryAddressText,
                      style: AppTextStyles.bodySmall,
                    ),
                  ),
                ],
              ),
            ],
            const Divider(height: 20, color: AppColors.divider),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${order.items.length} item${order.items.length == 1 ? '' : 's'} · '
                  '${Formatters.currency(order.totalAmount)}',
                  style: AppTextStyles.bodySmall,
                ),
                Text(
                  order.paymentMethod == 'cod'
                      ? 'Cash on delivery'
                      : 'Paid online',
                  style: AppTextStyles.caption,
                ),
              ],
            ),
            if (onShowMap != null || onChat != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (onShowMap != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onShowMap,
                        icon: const Icon(Icons.map_outlined),
                        label: const Text('Map'),
                      ),
                    ),
                  if (onShowMap != null && onChat != null)
                    const SizedBox(width: 8),
                  if (onChat != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onChat,
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: const Text('Chat'),
                      ),
                    ),
                ],
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: isUpdating ? null : onAction,
                  child: isUpdating
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.surface,
                          ),
                        )
                      : Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
