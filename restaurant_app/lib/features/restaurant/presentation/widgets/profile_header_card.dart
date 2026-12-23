import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../data/models/restaurant_model.dart';

/// Top of the Profile tab: restaurant photo and name, owner, partner ID, rating and the
/// approval badge, so the owner can read out their ID to support at a glance.
class ProfileHeaderCard extends StatelessWidget {
  final RestaurantModel restaurant;
  final String ownerName;
  final String partnerCode;

  const ProfileHeaderCard({
    super.key,
    required this.restaurant,
    required this.ownerName,
    required this.partnerCode,
  });

  @override
  Widget build(BuildContext context) {
    final approved = restaurant.isApproved;
    final badgeColor = approved ? AppColors.success : AppColors.warning;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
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
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.secondary,
            ),
            child: AppNetworkImage(
              url: restaurant.coverImageUrl,
              width: 96,
              height: 96,
              borderRadius: BorderRadius.circular(48),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            restaurant.name,
            textAlign: TextAlign.center,
            style: AppTextStyles.titleLarge,
          ),
          if (ownerName.isNotEmpty)
            Text(
              'Owner: $ownerName',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          Text(
            'Restaurant Partner ID: $partnerCode',
            key: const Key('profile-partner-code'),
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              _Pill(
                icon: approved
                    ? Icons.verified_rounded
                    : Icons.hourglass_top_rounded,
                label: approved ? 'Verified' : 'Pending approval',
                color: badgeColor,
              ),
              _Pill(
                icon: Icons.star_rounded,
                label: restaurant.totalReviews == 0
                    ? 'No ratings yet'
                    : '${restaurant.averageRating.toStringAsFixed(1)} '
                          '(${restaurant.totalReviews})',
                color: AppColors.secondaryDark,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _Pill({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(label, style: AppTextStyles.labelLarge.copyWith(color: color)),
        ],
      ),
    );
  }
}
