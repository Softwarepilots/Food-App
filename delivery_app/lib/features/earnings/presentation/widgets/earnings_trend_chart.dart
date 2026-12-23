import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/earnings_model.dart';
import 'earnings_display.dart';

/// "Earnings Trend": one gold bar per day for the last 7 days, drawn with plain widgets
/// (no chart package). Long-press a bar to see that day's amount.
class EarningsTrendChart extends StatelessWidget {
  final List<EarningsDayModel> daily;

  const EarningsTrendChart({super.key, required this.daily});

  static const double _chartHeight = 120;

  @override
  Widget build(BuildContext context) {
    final fractions = EarningsDisplay.barFractions([
      for (final d in daily) d.amount,
    ]);
    final hasAny = daily.any((d) => d.amount > 0);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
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
          Text('Earnings Trend', style: AppTextStyles.titleMedium),
          if (!hasAny) ...[
            const SizedBox(height: 4),
            Text(
              'No earnings in the last 7 days yet.',
              style: AppTextStyles.caption,
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: _chartHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < daily.length; i++)
                  Expanded(
                    child: Tooltip(
                      message:
                          '${Formatters.currency(daily[i].amount)} · ${daily[i].deliveries} deliveries',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          // A sliver of bar even on zero days, so the week's shape stays readable.
                          height: 4 + fractions[i] * (_chartHeight - 4),
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            gradient: const LinearGradient(
                              colors: [AppColors.secondary, AppColors.warning],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final day in daily)
                Expanded(
                  child: Text(
                    EarningsDisplay.weekdayLabel(day.date),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.caption,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
