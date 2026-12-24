import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/wallet_model.dart';
import 'wallet_display.dart';

/// Top of the Wallet: the balance in words, and while the Pilot holds cash, a bar of the
/// cash held against the limit that blocks new cash orders (#41 `cash_limit`).
class WalletBalanceCard extends StatelessWidget {
  final WalletModel wallet;

  const WalletBalanceCard({super.key, required this.wallet});

  @override
  Widget build(BuildContext context) {
    final owes = wallet.balance < 0;
    final explainer = WalletDisplay.balanceExplainer(wallet.balance);
    final fraction = WalletDisplay.cashLimitFraction(wallet);
    final atLimit = WalletDisplay.atCashLimit(wallet);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_balance_wallet_rounded,
                color: owes ? AppColors.warning : AppColors.secondary,
              ),
              const SizedBox(width: 8),
              Text('Wallet balance', style: AppTextStyles.titleMedium),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            WalletDisplay.balanceHeadline(wallet.balance),
            key: const Key('wallet-headline'),
            style: AppTextStyles.headlineSmall.copyWith(
              color: owes ? AppColors.error : AppColors.primaryDeep,
            ),
          ),
          if (explainer != null) ...[
            const SizedBox(height: 2),
            Text(explainer, style: AppTextStyles.bodySmall),
          ],
          const SizedBox(height: 6),
          Text(
            'Paid every Monday for the previous week',
            style: AppTextStyles.caption,
          ),
          if (fraction != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Cash held ${Formatters.currency(wallet.cashHeld)}',
                    style: AppTextStyles.labelLarge,
                  ),
                ),
                Text(
                  'Limit ${Formatters.currency(wallet.cashLimit!)}',
                  style: AppTextStyles.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                key: const Key('wallet-cash-bar'),
                value: fraction,
                minHeight: 10,
                backgroundColor: AppColors.chipBackground,
                color: atLimit
                    ? AppColors.error
                    : (fraction >= 0.75
                          ? AppColors.warning
                          : AppColors.primary),
              ),
            ),
          ],
          if (owes) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    atLimit ? Icons.block_rounded : Icons.info_outline_rounded,
                    size: 20,
                    color: atLimit ? AppColors.error : AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      atLimit
                          ? "You've reached your cash limit. Deposit cash with "
                                'Garuda to keep taking cash orders.'
                          : 'Deposit cash with Garuda to keep taking cash orders.',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
