import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Avatar, name, Rider ID and the verification chip at the top of My Profile.
///
/// The avatar shows initials: the KYC selfie (#58) comes back without a viewable link
/// for the rider, so there is no photo to show here.
class ProfileHeader extends StatelessWidget {
  final String fullName;
  final String pilotCode;
  final bool isVerified;

  const ProfileHeader({
    super.key,
    required this.fullName,
    required this.pilotCode,
    required this.isVerified,
  });

  /// "Muthu H" → "MH"; falls back to "?" for an empty name.
  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final chipColor = isVerified ? AppColors.success : AppColors.warning;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [AppColors.secondary, AppColors.primary],
            ),
          ),
          child: CircleAvatar(
            radius: 48,
            backgroundColor: AppColors.chipBackground,
            child: Text(
              initials(fullName),
              style: AppTextStyles.headlineLarge.copyWith(
                color: AppColors.primary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          fullName,
          style: AppTextStyles.headlineSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 2),
        Text(
          'Rider ID: $pilotCode',
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: isVerified
                ? AppColors.success
                : chipColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isVerified
                    ? Icons.verified_rounded
                    : Icons.hourglass_top_rounded,
                size: 16,
                color: isVerified ? AppColors.surface : chipColor,
              ),
              const SizedBox(width: 6),
              Text(
                isVerified ? 'Verified' : 'Pending verification',
                style: AppTextStyles.labelLarge.copyWith(
                  color: isVerified ? AppColors.surface : chipColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
