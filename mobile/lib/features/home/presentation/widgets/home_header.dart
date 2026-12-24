import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Home's maroon hero: location pill, notification bell, the Garuda logo and tagline,
/// with the search bar overlapping its bottom edge.
///
/// The logo artwork has a solid dark background, so the header darkens towards its
/// centre and the logo's edges are faded out with a radial mask. That way the artwork
/// blends into the header instead of showing as a black rectangle.
class HomeHeader extends StatelessWidget {
  final String locationLabel;
  final VoidCallback onLocationTap;
  final VoidCallback onNotificationsTap;
  final VoidCallback onSearchTap;
  final VoidCallback onFilterTap;

  const HomeHeader({
    super.key,
    required this.locationLabel,
    required this.onLocationTap,
    required this.onNotificationsTap,
    required this.onSearchTap,
    required this.onFilterTap,
  });

  static const double _searchHeight = 60;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(
            16,
            topInset + 8,
            16,
            _searchHeight / 2 + 20,
          ),
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.2),
              radius: 1.1,
              colors: [
                AppColors.primaryDeep,
                AppColors.primaryDark,
                AppColors.primary,
              ],
              stops: [0.0, 0.55, 1.0],
            ),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _LocationPill(label: locationLabel, onTap: onLocationTap),
                  _RoundIconButton(
                    icon: Icons.notifications_none_rounded,
                    onTap: onNotificationsTap,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const RadialGradient(
                  radius: 0.62,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0.0, 0.6, 1.0],
                ).createShader(rect),
                child: Image.asset(
                  'assets/images/logo.png',
                  height: 150,
                  fit: BoxFit.contain,
                ),
              ),
              Text(
                AppConstants.homeTagline,
                style: AppTextStyles.titleLarge.copyWith(
                  color: AppColors.secondary,
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: -_searchHeight / 2,
          child: _SearchBar(
            height: _searchHeight,
            onTap: onSearchTap,
            onFilterTap: onFilterTap,
          ),
        ),
      ],
    );
  }
}

class _LocationPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _LocationPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primaryDeep.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppColors.surface.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_on, color: AppColors.surface, size: 18),
              const SizedBox(width: 6),
              // Area names can be long: one line, cut short.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelLarge.copyWith(
                    color: AppColors.surface,
                  ),
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.surface,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _RoundIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primaryDeep.withValues(alpha: 0.35),
      shape: CircleBorder(
        side: BorderSide(color: AppColors.surface.withValues(alpha: 0.35)),
      ),
      child: IconButton(
        icon: Icon(icon, color: AppColors.surface),
        onPressed: onTap,
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  final double height;
  final VoidCallback onTap;
  final VoidCallback onFilterTap;

  const _SearchBar({
    required this.height,
    required this.onTap,
    required this.onFilterTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(height / 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(height / 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(left: 20),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        color: AppColors.textPrimary,
                        size: 26,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Search restaurants or cuisines',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(width: 1, height: height * 0.5, color: AppColors.divider),
            IconButton(
              tooltip: 'Filters',
              icon: const Icon(
                Icons.tune_rounded,
                color: AppColors.textPrimary,
              ),
              onPressed: onFilterTap,
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}
