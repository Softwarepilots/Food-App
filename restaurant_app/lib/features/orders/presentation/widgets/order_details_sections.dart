import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/order_model.dart';
import 'accept_countdown.dart';
import 'order_status_badge.dart';

/// "Order #GD123456", the status pill, when it was placed and (once accepted) the prep time.
class OrderStatusHeader extends StatelessWidget {
  final OrderModel order;

  const OrderStatusHeader({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: orderCardDecoration(),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.chipBackground,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              'Order #${order.orderNumber}',
              style: AppTextStyles.labelLarge,
            ),
          ),
          const SizedBox(height: 10),
          OrderStatusBadge(status: order.status, large: true),
          const SizedBox(height: 10),
          Text(
            'Placed ${Formatters.dateTime(order.createdAt)}',
            style: AppTextStyles.caption,
          ),
          if (order.estimatedPrepMinutes != null)
            Text(
              'Preparation time: ${order.estimatedPrepMinutes} min',
              style: AppTextStyles.caption,
            ),
          if (order.status == OrderStatus.placed &&
              order.acceptDeadline != null) ...[
            const SizedBox(height: 8),
            AcceptCountdown(deadline: order.acceptDeadline!),
          ],
        ],
      ),
    );
  }
}

/// A titled white card used for each Order Details section.
class OrderSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const OrderSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: orderCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Text(title, style: AppTextStyles.titleMedium),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

/// Icon + text line inside a section (customer name, phone, address, note).
class OrderInfoLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final TextStyle? style;

  const OrderInfoLine({
    super.key,
    required this.icon,
    required this.text,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: style ?? AppTextStyles.bodyMedium)),
        ],
      ),
    );
  }
}

/// One ordered dish: name (+ variant, add-ons, note), quantity and the server's line total.
class OrderItemLine extends StatelessWidget {
  final OrderItemModel item;

  const OrderItemLine({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final extras = [
      if (item.variantName != null && item.variantName!.isNotEmpty)
        item.variantName!,
      ...item.addonNames,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.foodName,
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (extras.isNotEmpty)
                  Text(extras.join(', '), style: AppTextStyles.caption),
                if (item.notes != null && item.notes!.isNotEmpty)
                  Text(
                    'Note: ${item.notes}',
                    style: AppTextStyles.caption.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              'x${item.quantity}',
              style: AppTextStyles.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 84,
            child: Text(
              Formatters.currency(item.lineTotal),
              style: AppTextStyles.bodyMedium,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}

/// The bill exactly as the server priced it; rows the payload doesn't carry are hidden.
class OrderBillSummary extends StatelessWidget {
  final OrderModel order;

  const OrderBillSummary({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final discount = order.discountAmount;
    return Column(
      children: [
        if (order.subtotal != null)
          OrderBillRow(
            label: 'Item total',
            value: Formatters.currency(order.subtotal!),
          ),
        if (order.packingCharge > 0)
          OrderBillRow(
            label: 'Packing charges',
            value: Formatters.currency(order.packingCharge),
          ),
        if (order.taxAmount != null)
          OrderBillRow(
            label: 'Taxes',
            value: Formatters.currency(order.taxAmount!),
          ),
        if (order.deliveryFee != null)
          OrderBillRow(
            label: 'Delivery fee',
            value: Formatters.currency(order.deliveryFee!),
          ),
        if (discount != null && discount > 0)
          OrderBillRow(
            label: 'Discount',
            value: '- ${Formatters.currency(discount)}',
            color: AppColors.success,
          ),
        if (order.roundOff != 0)
          OrderBillRow(
            label: 'Round off',
            value: order.roundOff > 0
                ? '+ ${Formatters.currency(order.roundOff)}'
                : '- ${Formatters.currency(-order.roundOff)}',
          ),
        const Divider(height: 20, color: AppColors.divider),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text('Total Amount', style: AppTextStyles.titleMedium),
            ),
            Text(
              Formatters.currency(order.totalAmount),
              style: AppTextStyles.titleLarge,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Payment', style: AppTextStyles.bodySmall),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                order.paymentMethod == 'cod'
                    ? 'Cash on delivery'
                    : (order.paymentStatus == 'paid'
                          ? 'Paid online'
                          : 'Online · ${order.paymentStatus}'),
                textAlign: TextAlign.end,
                style: AppTextStyles.bodySmall.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One "label … amount" line of a bill (customer bill, payout breakdown).
class OrderBillRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const OrderBillRow({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Text(value, style: AppTextStyles.bodyMedium.copyWith(color: color)),
        ],
      ),
    );
  }
}
