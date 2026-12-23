import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../profile/data/models/partner_profile_model.dart';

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

/// Avatar, name, Rider ID and the Online / Offline pill. The KYC selfie (#58) has no
/// download URL in the API, so the avatar shows the Pilot's initials.
class HomeProfileCard extends StatelessWidget {
  final String name;
  final String pilotCode;
  final PartnerProfileModel profile;
  final VoidCallback onTap;

  const HomeProfileCard({
    super.key,
    required this.name,
    required this.pilotCode,
    required this.profile,
    required this.onTap,
  });

  static String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'P';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final Color pillColor = switch (profile.status) {
      PartnerStatus.online => AppColors.success,
      PartnerStatus.onDelivery => AppColors.warning,
      PartnerStatus.offline => AppColors.textSecondary,
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: homeCardDecoration(),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.secondary,
              ),
              child: CircleAvatar(
                radius: 30,
                backgroundColor: AppColors.primary,
                child: Text(
                  _initials(name),
                  style: AppTextStyles.titleLarge.copyWith(
                    color: AppColors.surface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: AppTextStyles.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text('Rider ID: $pilotCode', style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _Pill(label: profile.status.label, color: pillColor),
                      if (!profile.isVerified)
                        const _Pill(
                          label: 'Not verified',
                          color: AppColors.error,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textDisabled,
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color color;

  const _Pill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTextStyles.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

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

/// "Go Online / Accept new orders" with the status switch (#39). Locked while on a delivery.
class GoOnlineCard extends StatelessWidget {
  final PartnerStatus status;
  final bool isUpdating;
  final ValueChanged<bool> onChanged;

  const GoOnlineCard({
    super.key,
    required this.status,
    required this.isUpdating,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final onDelivery = status == PartnerStatus.onDelivery;
    final online = status != PartnerStatus.offline;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: homeCardDecoration().copyWith(
        color: online
            ? AppColors.success.withValues(alpha: 0.08)
            : AppColors.surface,
      ),
      child: Row(
        children: [
          Icon(
            Icons.wifi_tethering_rounded,
            size: 30,
            color: online ? AppColors.success : AppColors.textDisabled,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  onDelivery
                      ? 'On a delivery'
                      : (online ? "You're Online" : 'Go Online'),
                  style: AppTextStyles.titleMedium,
                ),
                Text(
                  onDelivery
                      ? 'Finish it to take new orders'
                      : 'Accept new orders',
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
          if (isUpdating)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: AppColors.success,
                ),
              ),
            )
          else
            Switch(
              value: online,
              activeThumbColor: AppColors.surface,
              activeTrackColor: AppColors.success,
              onChanged: onDelivery ? null : onChanged,
            ),
        ],
      ),
    );
  }
}
