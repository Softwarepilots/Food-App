import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utils/formatters.dart';

/// Page title + a "System Online" status pill and today's date, matching the
/// header every admin screen uses instead of a plain `AppBar`.
class AdminPageHeader extends StatelessWidget {
  final String title;
  final List<Widget> actions;

  const AdminPageHeader({super.key, required this.title, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: Text(title, style: AppTextStyles.headlineSmall)),
        ...actions,
        if (actions.isNotEmpty) const SizedBox(width: 16),
        const _StatusPill(),
        const SizedBox(width: 16),
        Text(Formatters.longDate(DateTime.now()), style: AppTextStyles.bodySmall),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(
            'System Online',
            style: AppTextStyles.caption.copyWith(color: AppColors.success, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
