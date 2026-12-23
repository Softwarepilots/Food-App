import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/datasources/earnings_remote_datasource.dart';

/// Today / This Week / This Month switch at the top of Earnings.
class EarningsPeriodTabs extends StatelessWidget {
  final EarningsPeriod selected;
  final ValueChanged<EarningsPeriod> onChanged;

  const EarningsPeriodTabs({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          for (final period in EarningsPeriod.values)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(period),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: period == selected
                        ? AppColors.chipBackground
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border(
                      bottom: BorderSide(
                        color: period == selected
                            ? AppColors.primary
                            : AppColors.surface,
                        width: 2,
                      ),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    period.label,
                    style: AppTextStyles.labelLarge.copyWith(
                      color: period == selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      fontWeight: period == selected
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
