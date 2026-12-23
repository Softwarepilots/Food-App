import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../providers/phone_auth_provider.dart';
import '../widgets/pilot_auth_layout.dart';

/// Pilot login: enter the mobile number, get an OTP. A number with no Pilot account is
/// sent to Register by #66's 404 (see [PhoneAuthNotifier]).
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSending = ref.watch(phoneAuthProvider.select((s) => s.isSending));
    return PilotAuthLayout(
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: AppTextStyles.titleMedium.copyWith(color: AppColors.surface, letterSpacing: 1.2),
              cursorColor: AppColors.secondary,
              validator: Validators.indianMobile,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _getOtp(),
              decoration: pilotFieldDecoration(
                label: 'Mobile number',
                icon: Icons.phone_iphone_rounded,
                prefix: Text('+91  ', style: AppTextStyles.titleMedium.copyWith(color: AppColors.surface)),
              ),
            ),
            const SizedBox(height: 16),
            PilotGoldButton(
              label: 'Login with Mobile',
              icon: Icons.phone_iphone_rounded,
              isLoading: isSending,
              onPressed: _getOtp,
            ),
            const SizedBox(height: 10),
            Text(
              "We'll text you a 6-digit OTP to log in.",
              style: AppTextStyles.caption.copyWith(color: AppColors.surface.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                Text('New Pilot? ', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.surface)),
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
      ),
    );
  }
}
