import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../earnings/data/datasources/earnings_remote_datasource.dart';
import '../../../earnings/presentation/providers/earnings_provider.dart';

/// Wallet & Payouts header: this month's payout from #98 (delivered food sales minus Garuda's
/// commission). Deliberately not called a "balance": there is no payout system, so nothing
/// says how much of it has been transferred.
class PayoutSummaryCard extends ConsumerWidget {
  final VoidCallback onViewHistory;

  const PayoutSummaryCard({super.key, required this.onViewHistory});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earnings = ref.watch(earningsProvider(EarningsPeriod.month));
    final onMaroon = AppTextStyles.bodyMedium.copyWith(
      color: AppColors.surface.withValues(alpha: 0.85),
    );

    final Widget amount = earnings.when(
      data: (e) => Text(
        Formatters.currency(e.total),
        key: const Key('wallet-month-payout'),
        style: AppTextStyles.headlineLarge.copyWith(color: AppColors.surface),
      ),
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: SizedBox(
          height: 22,
          width: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: AppColors.secondary,
          ),
        ),
      ),
      error: (e, _) => Row(
        children: [
          Expanded(
            child: Text(Failure.fromException(e).message, style: onMaroon),
          ),
          TextButton(
            onPressed: () =>
                ref.invalidate(earningsProvider(EarningsPeriod.month)),
            child: Text(
              'Retry',
              style: AppTextStyles.labelLarge.copyWith(
                color: AppColors.secondary,
              ),
            ),
          ),
        ],
      ),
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
                      "This month's payout",
                      style: AppTextStyles.titleMedium.copyWith(
                        color: AppColors.surface,
                      ),
                    ),
                    amount,
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Delivered food sales minus Garuda commission', style: onMaroon),
          const SizedBox(height: 12),
          Align(
            child: FilledButton(
              onPressed: onViewHistory,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: AppColors.primaryDeep,
                textStyle: AppTextStyles.labelLarge,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 22),
              ),
              child: const Text('View history'),
            ),
          ),
        ],
      ),
    );
  }
}
