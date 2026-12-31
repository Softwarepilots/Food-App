import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../data/datasources/earnings_remote_datasource.dart';
import '../../data/incentive_rate_card.dart';
import '../providers/earnings_provider.dart';
import '../widgets/incentive_widgets.dart';

/// Rate Card & Incentives: the Daily Minimum Guarantee, today's order earning against it,
/// the order incentive tiers and the conditions. The numbers are the fixed rate card
/// ([IncentiveRateCard], display only); today's earning and orders are real (#93).
class IncentivesScreen extends ConsumerWidget {
  const IncentivesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(earningsProvider(EarningsPeriod.today));
    final earned = today.valueOrNull?.total;
    final completed = today.valueOrNull?.deliveries;
    final reached = completed == null
        ? null
        : IncentiveRateCard.reached(completed);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PilotAppBar(title: 'Rate Card & Incentives'),
      body: RefreshIndicator(
        onRefresh: () async {
          try {
            final _ = await ref.refresh(
              earningsProvider(EarningsPeriod.today).future,
            );
          } catch (_) {
            // Shown below; the rate card itself never needs the network.
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            const DailyGuaranteeCard(),
            const SizedBox(height: 12),
            _TodayCard(
              earned: earned,
              failure: today.hasError && !today.hasValue
                  ? Failure.fromException(today.error!)
                  : null,
              onViewDetails: () => context.go(RoutePaths.earnings),
            ),
            const SizedBox(height: 12),
            IncentiveSection(
              title: 'Daily Incentive Highlights',
              icon: Icons.star_rounded,
              child: Row(
                children: [
                  const Icon(
                    Icons.rocket_launch_rounded,
                    size: 36,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: 'Earn up to ',
                        style: AppTextStyles.bodyLarge,
                        children: [
                          TextSpan(
                            text:
                                '${Formatters.currency(IncentiveRateCard.maxDailyExtra)} extra',
                            style: AppTextStyles.titleLarge.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                          const TextSpan(text: ' with more orders today!'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            IncentiveSection(
              title: 'Daily Minimum Guarantee',
              icon: Icons.verified_user_rounded,
              child: GuaranteeProgress(earnedToday: earned ?? 0),
            ),
            const SizedBox(height: 12),
            IncentiveSection(
              title: 'Order Incentive',
              icon: Icons.local_fire_department_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    completed == null
                        ? 'Orders completed today: —'
                        : reached == null
                        ? 'Orders completed today: $completed. Complete 1 to reach the first tier.'
                        : 'Orders completed today: $completed. Tier reached: '
                              '${Formatters.currency(reached.incentive)} incentive.',
                    style: AppTextStyles.bodyMedium,
                  ),
                  const SizedBox(height: 10),
                  OrderIncentiveTable(completedToday: completed),
                ],
              ),
            ),
            const SizedBox(height: 12),
            IncentiveSection(
              title: 'Important Conditions',
              icon: Icons.info_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in IncentiveRateCard.importantConditions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('•  $line', style: AppTextStyles.bodyMedium),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => context.push(RoutePaths.offerConditions),
              icon: const Icon(Icons.rule_rounded),
              label: const Text('View offer conditions'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  final double? earned;
  final Failure? failure;
  final VoidCallback onViewDetails;

  const _TodayCard({
    required this.earned,
    required this.failure,
    required this.onViewDetails,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_rounded,
            size: 36,
            color: AppColors.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your Order Earnings today',
                  style: AppTextStyles.bodyMedium,
                ),
                Text(
                  failure != null
                      ? failure!.message
                      : earned == null
                      ? '—'
                      : Formatters.currency(earned!),
                  style: failure != null
                      ? AppTextStyles.bodySmall.copyWith(color: AppColors.error)
                      : AppTextStyles.headlineLarge,
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: onViewDetails,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            child: const Text('View Details'),
          ),
        ],
      ),
    );
  }
}
