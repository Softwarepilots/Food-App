import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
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
  String? _gender;
  bool _showGenderError = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _getOtp() async {
    final formOk = _formKey.currentState!.validate();
    setState(() => _showGenderError = _gender == null);
    if (!formOk || _gender == null) return;
    FocusScope.of(context).unfocus();
    final sent = await ref.read(phoneAuthProvider.notifier).sendCode(
          phoneNumber: '+91${_phoneController.text.trim()}',
          fullName: _nameController.text.trim(),
          gender: _gender,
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
            const SizedBox(height: 24),
            PartnerGoldButton(label: 'Get OTP', icon: Icons.sms_outlined, isLoading: isSending, onPressed: _getOtp),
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
