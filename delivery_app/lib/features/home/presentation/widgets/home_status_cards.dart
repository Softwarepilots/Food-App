import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The white rounded card every Home section sits on.
BoxDecoration homeCardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(18),
  boxShadow: [
    BoxShadow(
      color: AppColors.shadow,
      blurRadius: 14,
      offset: const Offset(0, 5),
    ),
  ],
);

/// The gold "Pending Orders" card: how many open orders (#40) are waiting right now.
class PendingOrdersCard extends StatelessWidget {
  /// Null while offline: the board isn't polled then, so there is no count to show.
  final int? count;
  final VoidCallback onTap;

  const PendingOrdersCard({
    super.key,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: [
              AppColors.secondary.withValues(alpha: 0.55),
              AppColors.secondary,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.secondary.withValues(alpha: 0.3),
              blurRadius: 12,
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                children: [
                  Text(
                    'Pending Orders',
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.primaryDeep,
                    ),
                  ),
                  Text(
                    count == null ? 'Go online to see orders' : '$count',
                    style: count == null
                        ? AppTextStyles.bodySmall.copyWith(
                            color: AppColors.primaryDeep,
                          )
                        : AppTextStyles.headlineLarge.copyWith(
                            color: AppColors.primaryDeep,
                          ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_rounded,
              color: AppColors.primaryDeep,
            ),
          ],
        ),
      ),
    );
  }
}
