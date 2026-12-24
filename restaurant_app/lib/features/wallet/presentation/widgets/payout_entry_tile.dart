import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/payout_entry_model.dart';

/// One payout ledger row: the order, when it was delivered, and how its payout was reached
/// (sales − commission), so the owner can check each figure.
class PayoutEntryTile extends StatelessWidget {
  final PayoutEntryModel entry;

  const PayoutEntryTile({super.key, required this.entry});

  @override
  Widget build(BuildContext context) {
    final delivered = entry.deliveredAt;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.receipt_long_outlined, color: AppColors.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('#${entry.orderNumber}', style: AppTextStyles.labelLarge),
                if (delivered != null)
                  Text(
                    'Delivered ${Formatters.dateTime(delivered)}',
                    style: AppTextStyles.caption,
                  ),
                const SizedBox(height: 4),
                Text(
                  'Sales ${Formatters.currency(entry.sales)}  ·  '
                  'Commission − ${Formatters.currency(entry.commission)}',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            Formatters.currency(entry.payout),
            style: AppTextStyles.labelLarge.copyWith(color: AppColors.success),
          ),
        ],
      ),
    );
  }
}
