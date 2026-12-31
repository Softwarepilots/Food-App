import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../data/incentive_rate_card.dart';
import '../widgets/incentive_widgets.dart';

/// Offer Conditions: what a Pilot must do for the guarantee and incentives, from the fixed
/// rate card ([IncentiveRateCard], display only). Opened from Rate Card & Incentives.
class OfferConditionsScreen extends StatelessWidget {
  const OfferConditionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PilotAppBar(title: 'Offer Conditions'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          IncentiveSection(
            title: '1. Mandatory Login',
            icon: Icons.schedule_rounded,
            child: ConditionLine(
              icon: Icons.login_rounded,
              label: 'Complete this slot: ${IncentiveRateCard.loginSlot}',
              value: IncentiveRateCard.loginSlotHours,
            ),
          ),
          const SizedBox(height: 12),
          IncentiveSection(
            title: '2. Other Condition',
            icon: Icons.block_rounded,
            child: Text(
              'Do not reject more than ${IncentiveRateCard.maxRejectedOrders} order in a day.',
              style: AppTextStyles.bodyMedium,
            ),
          ),
          const SizedBox(height: 12),
          IncentiveSection(
            title: '3. Delivery Partner Weather Pay',
            icon: Icons.cloud_rounded,
            child: Column(
              children: [
                for (final w in IncentiveRateCard.weatherPay)
                  ConditionLine(
                    icon: Icons.water_drop_rounded,
                    label: w.condition,
                    value: '+ ${Formatters.currency(w.perOrder)} per order',
                  ),
                const ConditionLine(
                  icon: Icons.check_circle_rounded,
                  label: 'Customer tips to the Pilot',
                  value: '100%',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IncentiveSection(
            title: '4. Daily Minimum Guarantee',
            icon: Icons.verified_user_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConditionLine(
                  icon: Icons.timer_outlined,
                  label: 'Minimum login time',
                  value: IncentiveRateCard.minimumLogin,
                ),
                ConditionLine(
                  icon: Icons.currency_rupee_rounded,
                  label: 'Minimum guarantee',
                  value:
                      '${Formatters.currency(IncentiveRateCard.dailyGuarantee)}/day',
                ),
                const SizedBox(height: 6),
                Text(
                  'Eligibility: be online for the minimum login time and reject no more '
                  'than ${IncentiveRateCard.maxRejectedOrders} order.',
                  style: AppTextStyles.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const IncentiveSection(
            title: '5. Order Incentive',
            icon: Icons.local_fire_department_rounded,
            child: OrderIncentiveTable(),
          ),
          const SizedBox(height: 12),
          Text(
            'Incentives and the guarantee are paid by Garuda after checking these conditions. '
            'Amounts may change; T&C apply.',
            style: AppTextStyles.caption,
          ),
        ],
      ),
    );
  }
}
