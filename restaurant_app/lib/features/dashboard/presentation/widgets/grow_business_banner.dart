import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Static "Grow Your Business with Garuda" banner; its button opens the Menu tab, the one
/// lever the owner has in the app today (photos, availability, new dishes).
class GrowBusinessBanner extends StatelessWidget {
  final VoidCallback onTap;

  const GrowBusinessBanner({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Grow Your Business',
                  style: AppTextStyles.titleLarge.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
                Text(
                  'with Garuda',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Great photos and an up-to-date menu bring more orders.',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.surface,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: onTap,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.secondary),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Update your menu'),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.trending_up_rounded,
            size: 64,
            color: AppColors.secondary,
          ),
        ],
      ),
    );
  }
}
