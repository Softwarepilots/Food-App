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
import '../widgets/incentive_home_widgets.dart';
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
            TodayEarningsCard(
              earned: earned,
              failure: today.hasError && !today.hasValue
                  ? Failure.fromException(today.error!)
                  : null,
              onViewDetails: () => context.go(RoutePaths.earnings),
            ),
            const SizedBox(height: 12),
            const IncentiveSection(
              title: 'Daily Incentive Highlights',
              icon: Icons.star_rounded,
              child: IncentiveHighlight(),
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
            const IncentiveSection(
              title: 'Important Conditions',
              icon: Icons.info_rounded,
              child: ImportantConditionsList(),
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
