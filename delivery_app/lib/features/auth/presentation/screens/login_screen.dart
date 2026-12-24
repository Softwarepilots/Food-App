import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../providers/phone_auth_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../support/presentation/screens/support_screen.dart';
import '../widgets/pilot_auth_layout.dart';
import '../widgets/pilot_login_widgets.dart';

/// Pilot login: enter the mobile number, get an OTP. A number with no Pilot account is
/// sent to Register by #66's 404 (see [PhoneAuthNotifier]).
/// Layout from the design: "Partner Login" rider artwork (`pilot_login_hero.jpg`), the cream
/// "Welcome Back!" card, the three promises and the "Together for a Better Tomorrow" strip.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _getOtp() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final sent = await ref
        .read(phoneAuthProvider.notifier)
        .sendCode(phoneNumber: '+91${_phoneController.text.trim()}');
    if (!mounted) return;
    if (sent) {
      context.push(RoutePaths.otp);
    } else {
      final failure = ref.read(phoneAuthProvider).failure;
      if (failure != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  /// "Login with Support": a rider who can't log in calls the support line (same number and
  /// dialer as Support → Call Support). Shows the number if the phone can't place calls.
  Future<void> _callSupport() async {
    var opened = false;
    try {
      opened = await launchUrl(
        SupportScreen.callUri(),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Call Garuda support on ${AppConstants.supportPhoneDisplay}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSending = ref.watch(phoneAuthProvider.select((s) => s.isSending));
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.primaryDark,
        body: Center(
          // Phone-shaped column on web and tablets, so the artwork isn't stretched.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      // The artwork; the card below overlaps its bottom edge, as in the design.
                      Padding(
                        padding: const EdgeInsets.only(bottom: 36),
                        child: Stack(
                          children: [
                            Image.asset(
                              'assets/images/pilot_login_hero.jpg',
                              fit: BoxFit.fitWidth,
                            ),
                            // Fades the artwork's lower edge into the page beside the card.
                            const Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      AppColors.primaryDark,
                                    ],
                                    stops: [0.85, 1.0],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 36,
                        child: Container(color: AppColors.primaryDark),
                      ),
                    ],
                  ),
                  Transform.translate(
                    offset: const Offset(0, -56),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: PilotLoginCard(child: _form(isSending)),
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -34),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: PilotPromisesRow(),
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -24),
                    child: Image.asset(
                      'assets/images/pilot_login_tagline.jpg',
                      fit: BoxFit.fitWidth,
                    ),
                  ),
                  SizedBox(height: bottomInset > 24 ? bottomInset - 24 : 0),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form(bool isSending) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Welcome Back!',
            textAlign: TextAlign.center,
            style: AppTextStyles.headlineSmall.copyWith(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const GoldDividerLabel(label: 'Login to continue'),
          const SizedBox(height: 18),
          TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: AppTextStyles.titleMedium.copyWith(
              color: AppColors.textPrimary,
              letterSpacing: 1.2,
            ),
            cursorColor: AppColors.primary,
            validator: Validators.indianMobile,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _getOtp(),
            decoration: InputDecoration(
              hintText: 'Mobile Number',
              counterText: '',
              filled: true,
              fillColor: AppColors.surface,
              prefixIcon: const Icon(
                Icons.phone_rounded,
                color: AppColors.primary,
              ),
              prefixText: '+91  ',
              prefixStyle: AppTextStyles.titleMedium.copyWith(
                color: AppColors.textPrimary,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: const BorderSide(
                  color: AppColors.secondary,
                  width: 1.6,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          PilotGoldButton(
            label: 'Continue',
            isLoading: isSending,
            onPressed: _getOtp,
          ),
          const SizedBox(height: 14),
          GoldDividerLabel(
            label: 'OR',
            style: AppTextStyles.labelLarge.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _callSupport,
            icon: const Icon(
              Icons.headset_mic_rounded,
              color: AppColors.primaryDark,
            ),
            label: Text(
              'Login with Support',
              style: AppTextStyles.labelLarge.copyWith(
                color: AppColors.primaryDark,
              ),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              side: const BorderSide(color: AppColors.primaryDark),
              shape: const StadiumBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              Text(
                'New Pilot? ',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
              GestureDetector(
                onTap: () => context.push(RoutePaths.register),
                child: Text(
                  'Register Here',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
