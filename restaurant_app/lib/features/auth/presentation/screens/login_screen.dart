import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../providers/phone_auth_provider.dart';
import '../widgets/email_login_form.dart';
import '../widgets/partner_auth_layout.dart';

/// Partner login: mobile number + OTP (#66) by default, or email + password (#4) for owners
/// who signed up with an email. A number with no Partner account is sent to Register by
/// #66's 404 (see [PhoneAuthNotifier]).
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

  @override
  Widget build(BuildContext context) {
    final isSending = ref.watch(phoneAuthProvider.select((s) => s.isSending));
    return PartnerAuthLayout(
      child: Column(
        children: [
          _LoginMethodSwitch(
            useEmail: _useEmail,
            onChanged: (v) => setState(() => _useEmail = v),
          ),
          const SizedBox(height: 18),
          if (_useEmail) const EmailLoginForm() else _phoneForm(isSending),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              Text(
                'New Restaurant Partner? ',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.surface,
                ),
              ),
              GestureDetector(
                onTap: () => context.push(RoutePaths.register),
                child: Text(
                  'Register Here',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.secondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _phoneForm(bool isSending) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: AppTextStyles.titleMedium.copyWith(
              color: AppColors.surface,
              letterSpacing: 1.2,
            ),
            cursorColor: AppColors.secondary,
            validator: Validators.indianMobile,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _getOtp(),
            decoration: partnerFieldDecoration(
              label: 'Mobile number',
              icon: Icons.phone_iphone_rounded,
              prefix: Text(
                '+91  ',
                style: AppTextStyles.titleMedium.copyWith(
                  color: AppColors.surface,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          PartnerGoldButton(
            label: 'Login with Mobile',
            icon: Icons.phone_iphone_rounded,
            isLoading: isSending,
            onPressed: _getOtp,
          ),
          const SizedBox(height: 10),
          Text(
            "We'll text you a 6-digit OTP to log in.",
            style: AppTextStyles.caption.copyWith(
              color: AppColors.surface.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mobile / Email pill toggle above the form.
class _LoginMethodSwitch extends StatelessWidget {
  final bool useEmail;
  final ValueChanged<bool> onChanged;

  const _LoginMethodSwitch({required this.useEmail, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget option(String label, IconData icon, bool selected, bool value) =>
        Expanded(
          child: GestureDetector(
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: selected ? AppColors.secondary : null,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected ? AppColors.primaryDeep : AppColors.surface,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: selected
                            ? AppColors.primaryDeep
                            : AppColors.surface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.primaryDeep.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.surface.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          option('Mobile', Icons.phone_iphone_rounded, !useEmail, false),
          option('Email', Icons.alternate_email_rounded, useEmail, true),
        ],
      ),
    );
  }
}
