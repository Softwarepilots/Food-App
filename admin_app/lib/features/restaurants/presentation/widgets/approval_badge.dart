import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Pill for the `approval_status` values, used for restaurants and their documents.
class ApprovalBadge extends StatelessWidget {
  final String status;

  const ApprovalBadge({super.key, required this.status});

  Color get _color {
    switch (status) {
      case 'approved':
        return AppColors.success;
      case 'rejected':
        return AppColors.error;
      default:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: _color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(status, style: AppTextStyles.caption.copyWith(color: _color, fontWeight: FontWeight.w600)),
    );
  }
}
