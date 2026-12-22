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
import '../../../../core/widgets/app_button.dart';
import '../widgets/auth_shell.dart';
import '../providers/auth_provider.dart';

/// First step of the phone+OTP flow — Garuda has no email/password login;
/// a first-time number is silently registered once its OTP is verified.
class PhoneEntryScreen extends ConsumerStatefulWidget {
  const PhoneEntryScreen({super.key});

  @override
  ConsumerState<PhoneEntryScreen> createState() => _PhoneEntryScreenState();
}

class _PhoneEntryScreenState extends ConsumerState<PhoneEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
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
    return AuthShell(
      badge: 'FOOD DELIVERY',
      title: 'Log in or sign up',
      subtitle: "Enter your mobile number and we'll send you a one-time code.",
      footer: Text(
        "By continuing, you agree to Garuda's Terms of Service and Privacy Policy.",
        textAlign: TextAlign.center,
        style: AppTextStyles.caption,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              // Digits only, at most 10: the +91 is fixed in front of the field.
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              validator: Validators.indianMobile,
              onFieldSubmitted: (_) => _submit(),
              style: AppTextStyles.titleMedium.copyWith(letterSpacing: 1.5),
              decoration: InputDecoration(
                labelText: 'Mobile number',
                hintText: '98765 43210',
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 14, right: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.phone_outlined, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        AppConstants.phoneCountryCode,
                        style: AppTextStyles.titleMedium,
                      ),
                      const SizedBox(width: 10),
                      Container(width: 1, height: 22, color: AppColors.border),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            AppButton(
              label: 'Continue',
              onPressed: _submit,
              isLoading: _isSubmitting,
            ),
          ],
        ),
      ),
    );
  }
}
