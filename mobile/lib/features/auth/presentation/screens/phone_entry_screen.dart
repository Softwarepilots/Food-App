import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../profile/data/legal_documents.dart';
import '../widgets/gold_pill_button.dart';
import '../providers/auth_provider.dart';

/// First step of the phone+OTP flow — Garuda has no email/password login;
/// a first-time number is silently registered once its OTP is verified.
/// Layout: the "Crave it. Get it. Faster!" artwork (`login_hero.jpg`), then the
/// "Welcome to Garuda!" card with the number field. No social sign-in: phone OTP only.
class PhoneEntryScreen extends ConsumerStatefulWidget {
  const PhoneEntryScreen({super.key});

  @override
  ConsumerState<PhoneEntryScreen> createState() => _PhoneEntryScreenState();
}

class _PhoneEntryScreenState extends ConsumerState<PhoneEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  bool _isSubmitting = false;

  /// Set once the user accepts the Terms & Conditions on [RoutePaths.termsAcceptance],
  /// which opens on the first Continue.
  bool _acceptedTerms = false;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_acceptedTerms) {
      final accepted = await context.push<bool>(RoutePaths.termsAcceptance);
      if (accepted != true || !mounted) return;
      _acceptedTerms = true;
      ref.read(authProvider.notifier).acceptTerms(LegalDetails.version);
    }
    setState(() => _isSubmitting = true);
    try {
      final phoneNumber =
          '${AppConstants.phoneCountryCode}${_phoneController.text.trim()}';
      final verificationId = await ref
          .read(authProvider.notifier)
          .sendLoginCode(
            phoneNumber: phoneNumber,
            onAutoVerified: (result) async {
              ref.read(authProvider.notifier).completeAutoVerifiedLogin(result);
            },
          );
      if (!mounted) return;
      // Auto-verified: already signed in, nothing more to do here.
      if (verificationId.isEmpty) return;
      context.push(
        RoutePaths.otpVerify,
        extra: {'phoneNumber': phoneNumber, 'verificationId': verificationId},
      );
    } catch (e) {
      if (!mounted) return;
      final failure = Failure.fromException(e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onDark = AppColors.surface;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.wine,
        body: Center(
          // Phone-shaped column on web and tablets, so the artwork isn't stretched.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset(
                    'assets/images/login_hero.jpg',
                    fit: BoxFit.fitWidth,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Welcome to Garuda!',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.headlineSmall.copyWith(
                              color: AppColors.secondary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Your favourite food & more, delivered fast',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: onDark,
                            ),
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            autofillHints: const [
                              AutofillHints.telephoneNumberNational,
                            ],
                            // Digits only, at most 10: the +91 is fixed in front of the field.
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(10),
                            ],
                            validator: Validators.indianMobile,
                            onFieldSubmitted: (_) => _submit(),
                            cursorColor: AppColors.secondary,
                            style: AppTextStyles.titleMedium.copyWith(
                              color: onDark,
                              letterSpacing: 1.5,
                            ),
                            decoration: _fieldDecoration(),
                          ),
                          const SizedBox(height: 18),
                          GoldPillButton(
                            label: 'Continue with Mobile Number',
                            leadingIcon: Icons.phone_rounded,
                            isLoading: _isSubmitting,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: 18),
                          _TermsLine(color: onDark),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Image.asset(
                    'assets/images/login_tagline.jpg',
                    fit: BoxFit.fitWidth,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// White-on-wine outlined field with the fixed +91 prefix.
  InputDecoration _fieldDecoration() {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: color, width: 1.3),
    );
    return InputDecoration(
      hintText: '98765 43210',
      hintStyle: AppTextStyles.titleMedium.copyWith(
        color: AppColors.surface.withValues(alpha: 0.45),
      ),
      filled: true,
      fillColor: AppColors.primaryDeep.withValues(alpha: 0.35),
      errorStyle: AppTextStyles.caption.copyWith(color: AppColors.secondary),
      enabledBorder: border(AppColors.surface.withValues(alpha: 0.35)),
      focusedBorder: border(AppColors.secondary),
      errorBorder: border(AppColors.secondary),
      focusedErrorBorder: border(AppColors.secondary),
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 16, right: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.phone_iphone_rounded,
              size: 20,
              color: AppColors.secondary,
            ),
            const SizedBox(width: 8),
            Text(
              AppConstants.phoneCountryCode,
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.surface,
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 1,
              height: 22,
              color: AppColors.surface.withValues(alpha: 0.35),
            ),
          ],
        ),
      ),
    );
  }
}

/// "By continuing, you agree to our Terms & Conditions and Privacy Policy" with the two
/// names underlined in gold, as in the design; each opens its policy page.
class _TermsLine extends StatelessWidget {
  final Color color;

  const _TermsLine({required this.color});

  /// A tappable span without a TapGestureRecognizer (which would need disposing).
  InlineSpan _link(
    BuildContext context,
    String text,
    String id,
    TextStyle style,
  ) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        onTap: () => context.push(RoutePaths.legalPage(id)),
        child: Text(text, style: style),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = AppTextStyles.caption.copyWith(color: color);
    final link = base.copyWith(
      color: AppColors.secondary,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.secondary,
    );
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          const TextSpan(text: 'By continuing, you agree to our\n'),
          _link(context, 'Terms & Conditions', 'terms', link),
          const TextSpan(text: ' and '),
          _link(context, 'Privacy Policy', 'privacy', link),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
