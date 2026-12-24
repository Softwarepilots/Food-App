import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Home's maroon top bar: menu (Settings), the Garuda logo with "Restaurant Partner" and the
/// notifications bell with the unread badge (#95). Same look as the Garuda Pilot header.
class DashboardHeader extends StatelessWidget {
  final int unreadCount;
  final VoidCallback onMenu;
  final VoidCallback onNotifications;

  const DashboardHeader({
    super.key,
    required this.unreadCount,
    required this.onMenu,
    required this.onNotifications,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primaryDeep, AppColors.primaryDark],
        ),
      ),
      child: SizedBox(
        height: 84,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Settings',
              onPressed: onMenu,
              icon: const Icon(Icons.menu_rounded, color: AppColors.surface),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // The logo artwork has a dark background: fade its edges into the header.
                  ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const RadialGradient(
                      radius: 0.62,
                      colors: [Colors.white, Colors.white, Colors.transparent],
                      stops: [0.0, 0.6, 1.0],
                    ).createShader(rect),
                    child: Image.asset('assets/images/logo.png', height: 56),
                  ),
                  Text(
                    'Restaurant Partner',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Notifications',
              onPressed: onNotifications,
              icon: Badge(
                isLabelVisible: unreadCount > 0,
                backgroundColor: AppColors.secondary,
                label: Text(
                  unreadCount > 99 ? '99+' : '$unreadCount',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.primaryDeep,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Icon(
                  Icons.notifications_none_rounded,
                  color: AppColors.surface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
