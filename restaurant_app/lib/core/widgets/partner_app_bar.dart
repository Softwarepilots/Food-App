import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// The Garuda Partner maroon header (every page except Home, whose header is custom).
/// One widget so every page gets the same gradient and white title instead of each
/// screen restyling the theme's white AppBar.
class PartnerAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;

  /// Shown before the title when there is no back button (Notifications' bell).
  final IconData? leadingIcon;

  /// E.g. a tab bar under the title.
  final PreferredSizeWidget? bottom;

  const PartnerAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leadingIcon,
    this.bottom,
  });

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return AppBar(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      iconTheme: const IconThemeData(color: AppColors.surface),
      actionsIconTheme: const IconThemeData(color: AppColors.surface),
      titleSpacing: canPop ? 0 : 20,
      flexibleSpace: const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primaryDeep, AppColors.primary],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
      ),
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingIcon != null && !canPop) ...[
            Icon(leadingIcon, color: AppColors.surface, size: 22),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.titleLarge.copyWith(
                color: AppColors.surface,
              ),
            ),
          ),
        ],
      ),
      actions: actions,
      bottom: bottom,
    );
  }
}
