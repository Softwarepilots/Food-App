import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/pressable_scale.dart';

class QuickActionRow extends StatelessWidget {
  final VoidCallback onOffers;
  final VoidCallback onFastDelivery;
  final VoidCallback onNearMe;
  final VoidCallback onPopular;

  const QuickActionRow({
    super.key,
    required this.onOffers,
    required this.onFastDelivery,
    required this.onNearMe,
    required this.onPopular,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _QuickAction(
            icon: Icons.card_giftcard_rounded,
            label: 'Offers',
            onTap: onOffers,
          ),
          _QuickAction(
            icon: Icons.delivery_dining_rounded,
            label: 'Fast Delivery',
            onTap: onFastDelivery,
          ),
          _QuickAction(
            icon: Icons.near_me_rounded,
            label: 'Near Me',
            onTap: onNearMe,
          ),
          _QuickAction(
            icon: Icons.workspace_premium_rounded,
            label: 'Popular',
            onTap: onPopular,
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 82,
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, AppColors.primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Icon(icon, color: AppColors.secondary, size: 32),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
