import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The cream "Welcome Back!" card from the Pilot login design, with its gold rim.
class PilotLoginCard extends StatelessWidget {
  final Widget child;

  const PilotLoginCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: AppColors.secondary, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.4),
            blurRadius: 18,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// A thin gold line on both sides of [label] ("Login to continue", "OR").
class GoldDividerLabel extends StatelessWidget {
  final String label;
  final TextStyle? style;

  const GoldDividerLabel({super.key, required this.label, this.style});

  @override
  Widget build(BuildContext context) {
    final line = Expanded(
      child: Container(
        height: 1,
        color: AppColors.secondary.withValues(alpha: 0.6),
      ),
    );
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style:
                style ??
                AppTextStyles.bodyMedium.copyWith(color: AppColors.textPrimary),
          ),
        ),
        line,
      ],
    );
  }
}

/// The three promises under the card: On-Time Deliveries, Best Earnings Opportunities,
/// Safe & Secure Platform. Gold icons, white text, gold dividers between them.
class PilotPromisesRow extends StatelessWidget {
  const PilotPromisesRow({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String text) => Expanded(
      child: Column(
        children: [
          Icon(icon, color: AppColors.secondary, size: 30),
          const SizedBox(height: 6),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.surface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    final divider = Container(
      width: 1,
      height: 64,
      color: AppColors.secondary.withValues(alpha: 0.6),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          item(Icons.bolt_rounded, 'On-Time\nDeliveries'),
          divider,
          item(Icons.emoji_events_rounded, 'Best Earnings\nOpportunities'),
          divider,
          item(Icons.verified_user_rounded, 'Safe & Secure\nPlatform'),
        ],
      ),
    );
  }
}
