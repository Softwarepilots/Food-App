import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../profile/data/models/partner_profile_model.dart';

/// Home's maroon top bar (Jan 2027 design): the Online / Offline pill, which is also the
/// #39 switch, then the notifications bell, Support and the Pilot's avatar (Profile).
class HomeHeader extends StatelessWidget {
  final String name;
  final PartnerStatus status;
  final bool isUpdating;
  final ValueChanged<bool> onStatusChanged;
  final int unreadCount;
  final VoidCallback onNotifications;
  final VoidCallback onSupport;
  final VoidCallback onProfile;

  const HomeHeader({
    super.key,
    required this.name,
    required this.status,
    required this.isUpdating,
    required this.onStatusChanged,
    required this.unreadCount,
    required this.onNotifications,
    required this.onSupport,
    required this.onProfile,
  });

  static String initials(String name) {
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
    return Container(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + 8,
        left: 14,
        right: 14,
        bottom: 18,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primaryDark, AppColors.primary],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      child: Row(
        children: [
          Flexible(
            child: Align(
              alignment: Alignment.centerLeft,
              child: StatusPill(
                status: status,
                isUpdating: isUpdating,
                onChanged: onStatusChanged,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundButton(
            tooltip: 'Notifications',
            onTap: onNotifications,
            child: Badge(
              isLabelVisible: unreadCount > 0,
              backgroundColor: AppColors.error,
              label: Text(
                unreadCount > 99 ? '99+' : '$unreadCount',
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.surface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                color: AppColors.surface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundButton(
            tooltip: 'Support',
            onTap: onSupport,
            child: const Icon(
              Icons.headset_mic_rounded,
              color: AppColors.surface,
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Profile',
            child: InkWell(
              onTap: onProfile,
              customBorder: const CircleBorder(),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.secondary,
                ),
                // The KYC selfie (#58) has no download URL in the API: initials instead.
                child: CircleAvatar(
                  radius: 21,
                  backgroundColor: AppColors.cream,
                  child: Text(
                    initials(name),
                    style: AppTextStyles.titleMedium.copyWith(
                      color: AppColors.primary,
                    ),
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

/// The green "● Online" / grey "● Offline" pill. Tapping it flips the status (#39); it is
/// locked while the Pilot is on a delivery.
class StatusPill extends StatelessWidget {
  final PartnerStatus status;
  final bool isUpdating;
  final ValueChanged<bool> onChanged;

  const StatusPill({
    super.key,
    required this.status,
    required this.isUpdating,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final onDelivery = status == PartnerStatus.onDelivery;
    final online = status != PartnerStatus.offline;
    final Color color = switch (status) {
      PartnerStatus.online => AppColors.success,
      PartnerStatus.onDelivery => AppColors.warning,
      PartnerStatus.offline => AppColors.textSecondary,
    };
    return Material(
      color: color,
      shape: const StadiumBorder(
        side: BorderSide(color: AppColors.surface, width: 1.5),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: isUpdating || onDelivery ? null : () => onChanged(!online),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isUpdating)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.surface,
                  ),
                )
              else
                const Icon(Icons.circle, size: 12, color: AppColors.surface),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  status.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium.copyWith(
                    color: AppColors.surface,
                  ),
                ),
              ),
              if (!onDelivery) ...[
                const SizedBox(width: 4),
                const Icon(
                  Icons.swap_horiz_rounded,
                  size: 16,
                  color: AppColors.surface,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  const _RoundButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.surface.withValues(alpha: 0.7),
              width: 1.5,
            ),
          ),
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}
