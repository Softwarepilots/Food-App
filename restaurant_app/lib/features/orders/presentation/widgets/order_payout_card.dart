import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/order_model.dart';
import 'order_details_sections.dart';

/// "Your Payout" on Order Details: how the server reached this order's payout (food value
/// minus Garuda's commission and the GST on it). Every figure is the one frozen on the order;
/// nothing is recomputed here. Shown only when the order carries `restaurant_payout`, so
/// orders placed before billing slabs keep just the customer bill.
class OrderPayoutCard extends StatelessWidget {
  final OrderModel order;

  const OrderPayoutCard({super.key, required this.order});

  String _minus(double value) => '- ${Formatters.currency(value)}';

  @override
  Widget build(BuildContext context) {
    final payout = order.restaurantPayout;
    if (payout == null) return const SizedBox.shrink();

    final bill = order.bill;
    final itemTotal = bill?.itemTotal ?? order.subtotal;
    final packing = bill?.packingCharge ?? order.packingCharge;
    final offer = bill?.restaurantDiscount ?? 0;
    final percent = order.commissionPercentLabel;
    final commission = order.commissionAmount;
    final commissionGst = order.commissionGst;

    return OrderSectionCard(
      title: 'Your Payout',
      icon: Icons.account_balance_wallet_outlined,
      children: [
        if (itemTotal != null)
          OrderBillRow(
            label: 'Item total',
            value: Formatters.currency(itemTotal),
          ),
        if (packing > 0)
          OrderBillRow(
            label: 'Packing charges',
            value: Formatters.currency(packing),
          ),
        if (offer > 0)
          OrderBillRow(
            label: 'Restaurant offer',
            value: _minus(offer),
            color: AppColors.error,
          ),
        if (commission != null)
          OrderBillRow(
            label: percent == null ? 'Commission' : 'Commission ($percent%)',
            value: _minus(commission),
            color: AppColors.error,
          ),
        if (commissionGst != null)
          OrderBillRow(
            label: 'GST on commission',
            value: _minus(commissionGst),
            color: AppColors.error,
          ),
        const Divider(height: 20, color: AppColors.divider),
        Row(
          children: [
            Expanded(
              child: Text('Your payout', style: AppTextStyles.titleMedium),
            ),
            Text(
              Formatters.currency(payout),
              style: AppTextStyles.titleLarge.copyWith(
                color: AppColors.success,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Payout = sales − commission − GST on commission. '
          'Garuda coupons don\'t reduce it.',
          style: AppTextStyles.caption,
        ),
      ],
    );
  }
}
