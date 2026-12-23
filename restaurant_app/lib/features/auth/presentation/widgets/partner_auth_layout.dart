import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The Garuda Partner auth look: the Partner rider artwork (`assets/images/partner_login.jpg`,
/// the design minus its baked-in status bar and buttons) on a deep-maroon page, then the
/// screen's own form.
/// Used by Login, Register and OTP so the three feel like one flow.
class PartnerAuthLayout extends StatelessWidget {
  final Widget child;

  /// A smaller hero for the form-heavy screens (Register, OTP).
  final bool compact;
  final VoidCallback? onBack;

  const PartnerAuthLayout({
    super.key,
    required this.child,
    this.compact = false,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.primaryDeep,
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.primaryDeep, AppColors.primaryDark],
            ),
          ),
          child: SingleChildScrollView(
            child: Column(
              children: [
                // The Garuda brand artwork (same on every app's login), with the back
                // button on top. Register and OTP crop it shorter to leave room for the form.
                Stack(
                  children: [
                    SizedBox(
                      // Login shows the full rider artwork (capped so the form still fits
                      // without scrolling); Register and OTP keep only the logo part.
                      height: compact
                          ? 220 + topInset
                          : math.min(
                              MediaQuery.sizeOf(context).width * 1200 / 727,
                              MediaQuery.sizeOf(context).height * 0.58,
                            ),
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            'assets/images/partner_login.jpg',
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                          ),
                          // Fades the artwork into the page so the form has no seam above it.
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  AppColors.primaryDeep,
                                ],
                                stops: [0.78, 1.0],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onBack != null)
                      Positioned(
                        top: topInset,
                        left: 4,
                        child: IconButton(
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: AppColors.surface,
                          ),
                          onPressed: onBack,
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    compact ? 8 : 0,
                    20,
                    MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The gold pill button from the design ("Login with Mobile").
class PartnerGoldButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool isLoading;
  final VoidCallback? onPressed;

  const PartnerGoldButton({
    super.key,
    required this.label,
    this.icon,
    this.isLoading = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            colors: [AppColors.secondary, AppColors.secondaryDark],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.secondary.withValues(alpha: 0.35),
              blurRadius: 14,
            ),
          ],
        ),
        child: ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: AppColors.primaryDeep,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
          ),
          child: isLoading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.primaryDeep,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 22),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.button.copyWith(
                          color: AppColors.primaryDeep,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// White-on-maroon outlined text field used on the auth screens.
InputDecoration partnerFieldDecoration({
  required String label,
  Widget? prefix,
  IconData? icon,
  Widget? suffix,
}) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: color, width: 1.3),
  );
  return InputDecoration(
    labelText: label,
    labelStyle: AppTextStyles.bodyMedium.copyWith(
      color: AppColors.surface.withValues(alpha: 0.75),
    ),
    floatingLabelStyle: AppTextStyles.bodyMedium.copyWith(
      color: AppColors.secondary,
    ),
    prefixIcon: icon == null ? null : Icon(icon, color: AppColors.secondary),
    prefix: prefix,
    suffixIcon: suffix,
    filled: true,
    fillColor: AppColors.primaryDeep.withValues(alpha: 0.45),
    counterText: '',
    errorStyle: AppTextStyles.caption.copyWith(color: AppColors.secondary),
    enabledBorder: border(AppColors.surface.withValues(alpha: 0.35)),
    focusedBorder: border(AppColors.secondary),
    errorBorder: border(AppColors.secondary),
    focusedErrorBorder: border(AppColors.secondary),
  );
}
