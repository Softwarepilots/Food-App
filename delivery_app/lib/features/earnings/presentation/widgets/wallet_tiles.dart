import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/wallet_model.dart';
import 'wallet_display.dart';

/// One wallet entry: what it was, when, and a green + / red − amount.
class WalletEntryTile extends StatelessWidget {
  final WalletEntryModel entry;

  const WalletEntryTile({super.key, required this.entry});

  IconData get _icon {
    switch (entry.kind) {
      case WalletEntryKind.riderEarning:
        return Icons.delivery_dining_rounded;
      case WalletEntryKind.cashCollected:
        return Icons.payments_outlined;
      case WalletEntryKind.cashDeposit:
        return Icons.savings_outlined;
      case WalletEntryKind.payout:
        return Icons.account_balance_rounded;
      case WalletEntryKind.adjustment:
      case WalletEntryKind.unknown:
        return Icons.tune_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final negative = entry.amount < 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(_icon, color: AppColors.primary, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  WalletDisplay.entryTitle(entry),
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  Formatters.dateTime(entry.createdAt),
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            WalletDisplay.signedAmount(entry.amount),
            style: AppTextStyles.labelLarge.copyWith(
              color: negative ? AppColors.error : AppColors.success,
            ),
          ),
        ],
      ),
    );
  }
}

/// One weekly statement: week, amount and Paid/Unpaid. Tapping opens its entries (#112).
class StatementTile extends StatelessWidget {
  final PayoutStatementModel statement;
  final VoidCallback onTap;

  const StatementTile({
    super.key,
    required this.statement,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              statement.isPaid
                  ? Icons.check_circle_rounded
                  : Icons.schedule_rounded,
              color: statement.isPaid ? AppColors.success : AppColors.warning,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    WalletDisplay.weekEnding(statement),
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    WalletDisplay.statementStatus(statement),
                    style: AppTextStyles.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              Formatters.currency(statement.amount),
              style: AppTextStyles.labelLarge,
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
