import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../providers/phone_auth_provider.dart';
import '../widgets/partner_auth_layout.dart';

/// Enter the 6-digit code Firebase texted. Success needs no navigation here: the router
/// leaves the auth screens once the owner is signed in (to restaurant Setup when new).
class OtpVerifyScreen extends ConsumerStatefulWidget {
  const OtpVerifyScreen({super.key});

  @override
  ConsumerState<OtpVerifyScreen> createState() => _OtpVerifyScreenState();
}

class _OtpVerifyScreenState extends ConsumerState<OtpVerifyScreen> {
  static const int _resendSeconds = 30;

  final _codeController = TextEditingController();
  Timer? _timer;
  int _secondsLeft = _resendSeconds;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_secondsLeft <= 1) timer.cancel();
      setState(() => _secondsLeft--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.length != 6) return;
    await ref.read(phoneAuthProvider.notifier).verify(code);
  }

  Future<void> _resend() async {
    _codeController.clear();
    if (await ref.read(phoneAuthProvider.notifier).resend()) _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(phoneAuthProvider);
    ref.listen<PhoneAuthState>(phoneAuthProvider, (previous, next) {
      if (next.failure != null && next.failure != previous?.failure && !next.notRegistered) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(next.failure!.message)));
      }
    });

    return PartnerAuthLayout(
      compact: true,
      onBack: () => context.pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Verify your number', style: AppTextStyles.headlineSmall.copyWith(color: AppColors.surface)),
          const SizedBox(height: 4),
          Text(
            'Enter the 6-digit code sent to ${state.phoneNumber}',
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.surface.withValues(alpha: 0.75)),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _codeController,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofillHints: const [AutofillHints.oneTimeCode],
            style: AppTextStyles.headlineLarge.copyWith(color: AppColors.surface, letterSpacing: 14),
            cursorColor: AppColors.secondary,
            onChanged: (value) {
              if (value.length == 6) _verify();
            },
            decoration: partnerFieldDecoration(label: 'OTP'),
          ),
          if (state.notRegistered) ...[
            const SizedBox(height: 12),
            _NotRegisteredBanner(onRegister: () => context.pushReplacement(RoutePaths.register)),
          ],
          const SizedBox(height: 20),
          PartnerGoldButton(
            label: 'Verify & Continue',
            icon: Icons.verified_user_outlined,
            isLoading: state.isVerifying,
            onPressed: _verify,
          ),
          const SizedBox(height: 14),
          Center(
            child: _secondsLeft > 0
                ? Text(
                    'Resend OTP in ${_secondsLeft}s',
                    style: AppTextStyles.bodySmall.copyWith(color: AppColors.surface.withValues(alpha: 0.7)),
                  )
                : TextButton(
                    onPressed: state.isSending ? null : _resend,
                    child: Text(
                      'Resend OTP',
                      style: AppTextStyles.labelLarge.copyWith(color: AppColors.secondary),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _NotRegisteredBanner extends StatelessWidget {
  final VoidCallback onRegister;

  const _NotRegisteredBanner({required this.onRegister});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.secondary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.secondary),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: AppColors.secondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'No Garuda Partner account for this number yet.',
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.surface),
            ),
          ),
          TextButton(
            onPressed: onRegister,
            child: Text('Register', style: AppTextStyles.labelLarge.copyWith(color: AppColors.secondary)),
          ),
        ],
      ),
    );
  }
}
