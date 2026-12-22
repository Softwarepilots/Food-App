import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Shared frame for the sign-in screens: a maroon brand panel (eagle, app badge) and a white
/// form card that always reaches the bottom of the screen, so short forms don't leave an
/// empty band under them. On wide screens (web, tablets) the two sit side by side.
class AuthShell extends StatelessWidget {
  /// Small gold pill on the brand panel, e.g. "RESTAURANT PARTNER".
  final String badge;
  final String title;
  final String subtitle;
  final Widget child;

  /// Pinned under the form at the bottom of the card (e.g. "New here? Sign up").
  final Widget? footer;

  /// Shows a back button on the brand panel (for screens pushed on top of login).
  final bool showBack;

  const AuthShell({
    super.key,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.child,
    this.footer,
    this.showBack = false,
  });

  static const double _wideBreakpoint = 900;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= _wideBreakpoint) {
            return Row(
              children: [
                Expanded(
                  child: _BrandPanel(
                    badge: badge,
                    showBack: showBack,
                    large: true,
                  ),
                ),
                SizedBox(
                  width: 520,
                  child: ColoredBox(
                    color: AppColors.surface,
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 56,
                          vertical: 40,
                        ),
                        child: _FormContent(
                          title: title,
                          subtitle: subtitle,
                          footer: footer,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BrandPanel(badge: badge, showBack: showBack),
                    Expanded(
                      child: Container(
                        decoration: const BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(32),
                          ),
                        ),
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                        child: SafeArea(
                          top: false,
                          child: _FormContent(
                            title: title,
                            subtitle: subtitle,
                            footer: footer,
                            fillHeight: true,
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FormContent extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? footer;

  /// Narrow layout: push the footer to the bottom of the card.
  final bool fillHeight;

  const _FormContent({
    required this.title,
    required this.subtitle,
    required this.child,
    this.footer,
    this.fillHeight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: fillHeight ? AppColors.border : AppColors.surface,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Text(title, style: AppTextStyles.headlineSmall),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 28),
        child,
        if (fillHeight) const Spacer() else const SizedBox(height: 24),
        if (footer != null) ...[const SizedBox(height: 16), footer!],
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Icon(
              Icons.verified_user_outlined,
              size: 14,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              'Secure sign-in · ${AppConstants.appName}',
              style: AppTextStyles.caption,
            ),
          ],
        ),
      ],
    );
  }
}

class _BrandPanel extends StatelessWidget {
  final String badge;
  final bool showBack;
  final bool large;

  const _BrandPanel({
    required this.badge,
    required this.showBack,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final logoHeight = large ? 200.0 : 120.0;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
      ),
      child: Stack(
        children: [
          // Soft gold rings: depth without another image asset.
          Positioned(
            top: -60,
            right: -40,
            child: _Ring(size: large ? 320 : 200),
          ),
          Positioned(
            bottom: large ? -80 : -30,
            left: -50,
            child: _Ring(size: large ? 260 : 150),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(24, large ? 48 : 12, 24, 32),
              child: Column(
                mainAxisAlignment: large
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showBack)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(
                          Icons.arrow_back,
                          color: AppColors.surface,
                        ),
                      ),
                    )
                  else
                    SizedBox(height: large ? 0 : 16),
                  Center(
                    child: Image.asset(
                      'assets/images/logo.png',
                      height: logoHeight,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.secondary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.secondary.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Text(
                        badge,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppConstants.appTagline,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.surface.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  final double size;

  const _Ring({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.secondary.withValues(alpha: 0.18),
          width: 18,
        ),
      ),
    );
  }
}
