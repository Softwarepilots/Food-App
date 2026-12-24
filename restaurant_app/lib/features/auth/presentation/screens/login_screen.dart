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
import '../widgets/email_login_form.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/partner_auth_layout.dart';
import '../widgets/partner_login_widgets.dart';

/// Partner login: mobile number + OTP (#66) by default, or email + password (#4) for owners
/// who signed up with an email. A number with no Partner account is sent to Register by
/// #66's 404 (see [PhoneAuthNotifier]).
/// Layout from the design: the "Grow Your Restaurant with Garuda" chef artwork
/// (`partner_login_hero.jpg`), the cream "Restaurant Login" card, three promises and the
/// "Together for a Better Tomorrow" strip.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  bool _useEmail = false;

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

  /// "Login with Support": an owner who can't log in calls the support line. The Support
  /// screen needs a session, so this dials directly; shows the number if it can't.
  Future<void> _callSupport() async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri(scheme: 'tel', path: AppConstants.supportPhone),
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
                      Image.asset(
                        'assets/images/partner_login_hero.jpg',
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
                              stops: [0.88, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  // The card overlaps the artwork's bottom edge, as in the design.
                  Transform.translate(
                    offset: const Offset(0, -30),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: PartnerLoginCard(child: _cardContent(isSending)),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: PartnerPromisesRow(),
                  ),
                  Image.asset(
                    'assets/images/partner_login_tagline.jpg',
                    fit: BoxFit.fitWidth,
                  ),
                  SizedBox(height: bottomInset),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardContent(bool isSending) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GoldDivided(
          child: Text(
            'Restaurant Login',
            textAlign: TextAlign.center,
            style: AppTextStyles.headlineSmall.copyWith(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          'Manage Your Restaurant Easily',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.primaryDark,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 14),
        LoginMethodSwitch(
          useEmail: _useEmail,
          onChanged: (v) => setState(() => _useEmail = v),
        ),
        const SizedBox(height: 14),
        if (_useEmail) const EmailLoginForm() else _phoneForm(isSending),
        const SizedBox(height: 12),
        GoldDivided(
          child: Text(
            'OR',
            style: AppTextStyles.labelLarge.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 10),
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
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            Text(
              'New Restaurant Partner? ',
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
    );
  }

  Widget _phoneForm(bool isSending) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
            decoration: creamFieldDecoration(
              hint: 'Mobile Number',
              icon: Icons.phone_rounded,
              prefixText: '+91  ',
            ),
          ),
          const SizedBox(height: 14),
          PartnerGoldButton(
            label: 'Continue',
            isLoading: isSending,
            onPressed: _getOtp,
          ),
        ],
      ),
    );
  }
}
