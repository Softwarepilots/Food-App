import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Shared frame for the sign-in screens: the Garuda brand artwork and a white
/// form card that always reaches the bottom of the screen, so short forms don't leave an
/// empty band under them. On wide screens (web, tablets) the two sit side by side.
class AuthShell extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  /// Pinned under the form at the bottom of the card (e.g. "New here? Sign up").
  final Widget? footer;

  /// Shows a back button on the brand panel (for screens pushed on top of login).
  final bool showBack;

  const AuthShell({
    super.key,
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
                Expanded(child: _BrandPanel(showBack: showBack, large: true)),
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
                    _BrandPanel(showBack: showBack),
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

/// The Garuda brand artwork (`assets/images/login_brand.jpg`: eagle "G", GARUDA, "Good
/// Food... Good Mood..."), with only a back button on top when needed. The artwork's own maroon background
/// matches [AppColors.primaryDark], so on wide screens it sits centred on that colour.
class _BrandPanel extends StatelessWidget {
  final bool showBack;
  final bool large;

  const _BrandPanel({required this.showBack, this.large = false});

  /// Width / height of the cropped artwork (778 x 718).
  static const double _artAspect = 778 / 718;

  @override
  Widget build(BuildContext context) {
    final art = Image.asset(
      'assets/images/login_brand.jpg',
      fit: large ? BoxFit.contain : BoxFit.cover,
    );
    final overlay = SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        child: Align(
          alignment: Alignment.topLeft,
          child: showBack
              ? IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, color: AppColors.surface),
                )
              : const SizedBox.shrink(),
        ),
      ),
    );

    if (large) {
      return ColoredBox(
        color: AppColors.primaryDark,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(padding: const EdgeInsets.all(48), child: art),
            ),
            overlay,
          ],
        ),
      );
    }
    return ColoredBox(
      color: AppColors.primaryDark,
      child: AspectRatio(
        aspectRatio: _artAspect,
        child: Stack(fit: StackFit.expand, children: [art, overlay]),
      ),
    );
  }
}
