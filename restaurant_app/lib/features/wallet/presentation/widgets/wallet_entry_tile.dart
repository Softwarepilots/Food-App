import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/wallet_model.dart';

/// "+ ₹120.00" / "− ₹120.00": the sign is spelled out so a payout never reads as income.
String signedCurrency(double amount) =>
    '${amount < 0 ? '−' : '+'} ${Formatters.currency(amount.abs())}';

/// One wallet entry: an order's earning (+), a payout Garuda made (−) or an adjustment (±).
class WalletEntryTile extends StatelessWidget {
  final WalletEntryModel entry;

  const WalletEntryTile({super.key, required this.entry});

  IconData get _icon => switch (entry.kind) {
    WalletEntryModel.earning => Icons.receipt_long_outlined,
    WalletEntryModel.payout => Icons.account_balance_outlined,
    _ => Icons.tune_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final created = entry.createdAt;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(_icon, color: AppColors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: AppTextStyles.labelLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (created != null)
                  Text(
                    Formatters.dateTime(created),
                    style: AppTextStyles.caption,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            signedCurrency(entry.amount),
            style: AppTextStyles.labelLarge.copyWith(
              color: entry.amount < 0
                  ? AppColors.textPrimary
                  : AppColors.success,
            ),
          ),
        ],
      ),
    );
  }
}
