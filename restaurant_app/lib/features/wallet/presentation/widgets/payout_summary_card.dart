import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../earnings/data/datasources/earnings_remote_datasource.dart';
import '../../../earnings/presentation/providers/earnings_provider.dart';
import '../../data/models/wallet_model.dart';

/// Wallet & Payouts header: the wallet balance from #111. Positive reads "Garuda owes you",
/// negative (an adjustment took more than was owed) reads "You owe Garuda". This month's
/// earnings (#98) stay as a secondary line, since the balance drops after each payout.
class PayoutSummaryCard extends ConsumerWidget {
  final WalletModel wallet;
  final VoidCallback onViewEarnings;

  const PayoutSummaryCard({
    super.key,
    required this.wallet,
    required this.onViewEarnings,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(earningsProvider(EarningsPeriod.month)).valueOrNull;
    final onMaroon = AppTextStyles.bodyMedium.copyWith(
      color: AppColors.surface.withValues(alpha: 0.85),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDeep, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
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
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: AppColors.primaryDeep,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wallet.owesGaruda ? 'You owe Garuda' : 'Garuda owes you',
                      key: const Key('wallet-balance-label'),
                      style: AppTextStyles.titleMedium.copyWith(
                        color: AppColors.surface,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Formatters.currency(wallet.balance.abs()),
                        key: const Key('wallet-balance'),
                        style: AppTextStyles.headlineLarge.copyWith(
                          color: wallet.owesGaruda
                              ? AppColors.secondary
                              : AppColors.surface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Paid every Monday for the previous week', style: onMaroon),
          if (month != null)
            Text(
              "This month's earnings: ${Formatters.currency(month.total)}",
              key: const Key('wallet-month-payout'),
              style: onMaroon,
            ),
          const SizedBox(height: 12),
          Align(
            child: FilledButton(
              onPressed: onViewEarnings,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: AppColors.primaryDeep,
                textStyle: AppTextStyles.labelLarge,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 22),
              ),
              child: const Text('Order earnings'),
            ),
          ),
        ],
      ),
    );
  }
}
