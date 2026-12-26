import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../widgets/email_code_dialog.dart';
import '../providers/auth_provider.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../settings/presentation/screens/legal_page_screen.dart';
import '../providers/phone_auth_provider.dart';
import '../widgets/gender_selector.dart';
import '../widgets/partner_auth_layout.dart';

/// New Partner: owner name, mobile number and gender, then the OTP. #66 creates the owner
/// account; the restaurant, its documents and location follow on Setup.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String? _gender;
  String? _emailError;
  bool _isSendingEmail = false;
  bool _showGenderError = false;
  bool _acceptedTerms = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Emails a code to the address and waits for it. Null if the owner didn't get through.
  Future<String?> _verifyEmail(String email) async {
    final auth = ref.read(authProvider.notifier);
    setState(() => _isSendingEmail = true);
    try {
      await auth.requestEmailCode(email);
    } catch (e) {
      if (!mounted) return null;
      final failure = Failure.fromException(e);
      final errors = failure.fieldErrors['email'];
      if (errors is List && errors.isNotEmpty) {
        setState(() => _emailError = errors.first.toString());
        _formKey.currentState!.validate();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
      }
      return null;
    } finally {
      if (mounted) setState(() => _isSendingEmail = false);
    }
    if (!mounted) return null;
    String? verified;
    await showEmailCodeDialog(
      context,
      email: email,
      onSubmit: (code) async {
        await auth.verifyEmailCode(email: email, code: code);
        verified = code;
      },
    );
    return verified;
  }

  Future<void> _getOtp() async {
    _emailError = null;
    final formOk = _formKey.currentState!.validate();
    setState(() => _showGenderError = _gender == null);
    if (!formOk || _gender == null) return;
    FocusScope.of(context).unfocus();
    if (!_acceptedTerms && !await _openTerms()) return;
    final email = _emailController.text.trim();
    final emailCode = await _verifyEmail(email);
    if (emailCode == null || !mounted) return;
    final sent = await ref.read(phoneAuthProvider.notifier).sendCode(
          phoneNumber: '+91${_phoneController.text.trim()}',
          fullName: _nameController.text.trim(),
          gender: _gender,
          email: email,
          password: _passwordController.text,
          emailCode: emailCode,
        );
    if (!mounted) return;
    if (sent) {
      context.push(RoutePaths.otp);
    } else {
      final failure = ref.read(phoneAuthProvider).failure;
      if (failure != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  /// Opens the terms with the agreement card; true once the user accepted them.
  Future<bool> _openTerms() async {
    final accepted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const LegalPageScreen.acceptTerms()),
    );
    if (accepted == true && mounted) setState(() => _acceptedTerms = true);
    return accepted == true;
  }

  @override
  Widget build(BuildContext context) {
    final isSending = ref.watch(phoneAuthProvider.select((s) => s.isSending));
    final fieldStyle = AppTextStyles.bodyLarge.copyWith(color: AppColors.surface);
    return PartnerAuthLayout(
      compact: true,
      onBack: () => context.pop(),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Become a Garuda Partner', style: AppTextStyles.headlineSmall.copyWith(color: AppColors.surface)),
            const SizedBox(height: 4),
            Text(
              'Owner details first. Your restaurant, documents and location come next.',
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.surface.withValues(alpha: 0.75)),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              style: fieldStyle,
              cursorColor: AppColors.secondary,
              validator: Validators.fullName,
              decoration: partnerFieldDecoration(label: 'Owner name', icon: Icons.person_outline_rounded),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: fieldStyle,
              cursorColor: AppColors.secondary,
              validator: Validators.indianMobile,
              decoration: partnerFieldDecoration(
                label: 'Mobile number',
                icon: Icons.phone_iphone_rounded,
                prefix: Text('+91  ', style: fieldStyle),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              style: fieldStyle,
              cursorColor: AppColors.secondary,
              validator: (v) => Validators.email(v) ?? _emailError,
              onChanged: (_) => _emailError = null,
              decoration: partnerFieldDecoration(label: 'Email', icon: Icons.alternate_email_rounded),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: true,
              style: fieldStyle,
              cursorColor: AppColors.secondary,
              validator: Validators.newPassword,
              decoration: partnerFieldDecoration(label: 'Password', icon: Icons.lock_outline_rounded),
            ),
            const SizedBox(height: 18),
            Text('Gender', style: AppTextStyles.labelLarge.copyWith(color: AppColors.surface)),
            const SizedBox(height: 8),
            GenderSelector(
              value: _gender,
              onChanged: (value) => setState(() {
                _gender = value;
                _showGenderError = false;
              }),
            ),
            if (_showGenderError) ...[
              const SizedBox(height: 6),
              Text('Please choose your gender', style: AppTextStyles.caption.copyWith(color: AppColors.secondary)),
            ],
            const SizedBox(height: 14),
            _TermsRow(
              accepted: _acceptedTerms,
              onTap: _acceptedTerms ? () => setState(() => _acceptedTerms = false) : _openTerms,
            ),
            const SizedBox(height: 18),
            PartnerGoldButton(label: 'Get OTP', icon: Icons.sms_outlined, isLoading: isSending || _isSendingEmail, onPressed: _getOtp),
            const SizedBox(height: 16),
            Center(
              child: GestureDetector(
                onTap: () => context.pop(),
                child: Text.rich(
                  TextSpan(
                    text: 'Already a Partner? ',
                    style: AppTextStyles.bodyMedium.copyWith(color: AppColors.surface),
                    children: [
                      TextSpan(
                        text: 'Log in',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "I agree to the Terms & Conditions" under the form, on the dark auth background. Ticking
/// it opens the terms, since they're accepted on that page's agreement card.
class _TermsRow extends StatelessWidget {
  final bool accepted;
  final VoidCallback onTap;

  const _TermsRow({required this.accepted, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final base = AppTextStyles.bodySmall.copyWith(color: AppColors.surface);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        children: [
          Checkbox(
            value: accepted,
            onChanged: (_) => onTap(),
            shape: const CircleBorder(),
            side: BorderSide(color: AppColors.surface.withValues(alpha: 0.7), width: 1.5),
            activeColor: AppColors.secondary,
            checkColor: AppColors.primaryDeep,
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: base,
                children: [
                  const TextSpan(text: 'I have read and agree to the '),
                  TextSpan(
                    text: 'Terms & Conditions',
                    style: base.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.secondary,
                    ),
                  ),
                  const TextSpan(text: ' and Privacy Policy.'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
