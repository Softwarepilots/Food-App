import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../providers/forgot_password_provider.dart';

/// "Forgot password?" from Login: email → 6-digit code + new password (#77 / #78).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  /// Pre-fills the email typed on the login screen.
  final String? initialEmail;

  const ForgotPasswordScreen({super.key, this.initialEmail});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _emailFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();
  late final _emailController = TextEditingController(
    text: widget.initialEmail ?? '',
  );
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _hidePassword = true;
  bool _hideConfirm = true;

  /// Field errors from the server (e.g. a wrong code), shown until that field is edited.
  Map<String, dynamic> _serverErrors = const {};

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _serverError(String field) {
    final value = _serverErrors[field];
    if (value is List && value.isNotEmpty) return value.first.toString();
    if (value is String) return value;
    return null;
  }

  void _clearServerError(String field) {
    if (_serverErrors.containsKey(field)) {
      setState(() => _serverErrors = {..._serverErrors}..remove(field));
    }
  }

  void _showFailure() {
    final failure = ref.read(forgotPasswordProvider).failure;
    if (failure == null || !mounted) return;
    setState(() => _serverErrors = failure.fieldErrors);
    if (failure.fieldErrors.isNotEmpty) {
      _emailFormKey.currentState?.validate();
      _resetFormKey.currentState?.validate();
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(failure.message)));
  }

  Future<void> _sendCode() async {
    FocusScope.of(context).unfocus();
    setState(() => _serverErrors = const {});
    if (!_emailFormKey.currentState!.validate()) return;
    final ok = await ref
        .read(forgotPasswordProvider.notifier)
        .requestCode(_emailController.text);
    if (!ok) _showFailure();
  }

  Future<void> _resend() async {
    final ok = await ref.read(forgotPasswordProvider.notifier).resendCode();
    if (!mounted) return;
    if (!ok) return _showFailure();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('A new code is on its way.')));
  }

  Future<void> _reset() async {
    FocusScope.of(context).unfocus();
    setState(() => _serverErrors = const {});
    if (!_resetFormKey.currentState!.validate()) return;
    final ok = await ref
        .read(forgotPasswordProvider.notifier)
        .resetPassword(
          code: _codeController.text,
          newPassword: _passwordController.text,
        );
    if (!mounted) return;
    if (!ok) return _showFailure();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Password changed. Log in with your new password.'),
      ),
    );
    context.pop();
  }

  Widget _visibilityToggle(bool hidden, VoidCallback onPressed) {
    return IconButton(
      tooltip: hidden ? 'Show password' : 'Hide password',
      icon: Icon(
        hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        size: 20,
      ),
      onPressed: onPressed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(forgotPasswordProvider);
    final onCodeStep = state.step == ForgotPasswordStep.code;

    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: onCodeStep ? _codeStep(state) : _emailStep(state),
        ),
      ),
    );
  }

  Widget _emailStep(ForgotPasswordState state) {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Forgot your password?', style: AppTextStyles.titleLarge),
          const SizedBox(height: 8),
          Text(
            "Enter your account's email and we'll send you a 6-digit code to set a new password.",
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.done,
            validator: (v) => Validators.email(v) ?? _serverError('email'),
            onChanged: (_) => _clearServerError('email'),
            onFieldSubmitted: (_) => _sendCode(),
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.email_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 24),
          AppButton(
            label: 'Send code',
            onPressed: _sendCode,
            isLoading: state.isLoading,
          ),
        ],
      ),
    );
  }

  Widget _codeStep(ForgotPasswordState state) {
    return Form(
      key: _resetFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Check your email', style: AppTextStyles.titleLarge),
          const SizedBox(height: 8),
          Text(
            'If ${state.email} has an account, a 6-digit code is on its way. It expires in 10 minutes.',
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _codeController,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            validator: (v) => Validators.resetCode(v) ?? _serverError('code'),
            onChanged: (_) => _clearServerError('code'),
            decoration: const InputDecoration(
              labelText: '6-digit code',
              prefixIcon: Icon(Icons.pin_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            obscureText: _hidePassword,
            autofillHints: const [AutofillHints.newPassword],
            validator: (v) =>
                Validators.newPassword(v) ?? _serverError('new_password'),
            onChanged: (_) => _clearServerError('new_password'),
            decoration: InputDecoration(
              labelText: 'New password',
              helperText: 'At least 8 characters',
              prefixIcon: const Icon(Icons.lock_outline, size: 20),
              suffixIcon: _visibilityToggle(
                _hidePassword,
                () => setState(() => _hidePassword = !_hidePassword),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmController,
            obscureText: _hideConfirm,
            validator: (v) =>
                Validators.confirmPassword(v, _passwordController.text),
            onFieldSubmitted: (_) => _reset(),
            decoration: InputDecoration(
              labelText: 'Confirm new password',
              prefixIcon: const Icon(Icons.lock_outline, size: 20),
              suffixIcon: _visibilityToggle(
                _hideConfirm,
                () => setState(() => _hideConfirm = !_hideConfirm),
              ),
            ),
          ),
          const SizedBox(height: 24),
          AppButton(
            label: 'Reset password',
            onPressed: _reset,
            isLoading: state.isLoading,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: state.isLoading
                    ? null
                    : ref.read(forgotPasswordProvider.notifier).changeEmail,
                child: const Text('Use a different email'),
              ),
              TextButton(
                onPressed: state.isLoading ? null : _resend,
                child: const Text('Resend code'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
