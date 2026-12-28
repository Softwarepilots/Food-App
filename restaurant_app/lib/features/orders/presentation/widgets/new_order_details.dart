import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/order_model.dart';
import 'order_status_badge.dart';

/// The New Order Request's body: who and where, what to cook, any note. White cards with a
/// maroon heading so the details stand out from the ivory page, all in the app's Poppins
/// styles (the owner reads this at a glance in a busy kitchen).
class NewOrderDetails extends StatelessWidget {
  final OrderModel order;

  const NewOrderDetails({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final itemCount = order.items.fold<int>(0, (sum, i) => sum + i.quantity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (order.customerName.isNotEmpty ||
            order.deliveryAddressText.isNotEmpty)
          _Card(
            title: 'Customer & delivery',
            children: [
              if (order.customerName.isNotEmpty)
                _Detail(
                  icon: Icons.person_rounded,
                  label: 'Customer',
                  value: order.customerName,
                ),
              if (order.customerName.isNotEmpty &&
                  order.deliveryAddressText.isNotEmpty)
                const Divider(height: 20, color: AppColors.divider),
              if (order.deliveryAddressText.isNotEmpty)
                _Detail(
                  icon: Icons.location_on_rounded,
                  label: 'Delivery address',
                  value: order.deliveryAddressText,
                ),
            ],
          ),
        _Card(
          title: 'Items ($itemCount)',
          children: [
            for (final (index, item) in order.items.indexed) ...[
              if (index > 0)
                const Divider(height: 16, color: AppColors.divider),
              _ItemRow(item: item),
            ],
          ],
        ),
        if (order.notes != null && order.notes!.isNotEmpty)
          _Card(
            title: 'Customer note',
            highlight: true,
            children: [Text(order.notes!, style: AppTextStyles.bodyLarge)],
          ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  final String title;
  final List<Widget> children;

  /// Gold edge: the customer note must not be missed.
  final bool highlight;

  const _Card({
    required this.title,
    required this.children,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final decoration = orderCardDecoration();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: highlight
          ? decoration.copyWith(
              border: Border.all(color: AppColors.secondary, width: 1.5),
            )
          : decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: AppTextStyles.caption.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _Detail({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: const BoxDecoration(
            color: AppColors.chipBackground,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: AppColors.primary, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTextStyles.caption),
              const SizedBox(height: 2),
              Text(value, style: AppTextStyles.titleMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  final OrderItemModel item;

  const _ItemRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final extras = [
      ?item.variantName,
      ...item.addonNames,
    ].where((e) => e.isNotEmpty).join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          constraints: const BoxConstraints(minWidth: 40),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '${item.quantity} ×',
            textAlign: TextAlign.center,
            style: AppTextStyles.titleMedium.copyWith(color: AppColors.surface),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.foodName, style: AppTextStyles.titleMedium),
              if (extras.isNotEmpty) Text(extras, style: AppTextStyles.caption),
              if (item.notes != null && item.notes!.isNotEmpty)
                Text('Note: ${item.notes}', style: AppTextStyles.caption),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          Formatters.currency(item.lineTotal),
          style: AppTextStyles.bodyMedium,
        ),
      ],
    );
  }
}
