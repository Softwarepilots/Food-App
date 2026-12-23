import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../providers/auth_provider.dart';
import 'partner_auth_layout.dart';

/// Login's Email tab: email + password (#4) for owners who have one, with Forgot password
/// (#77/#78). Phone OTP stays the default; the router leaves Login once signed in.
class EmailLoginForm extends ConsumerStatefulWidget {
  const EmailLoginForm({super.key});

  @override
  ConsumerState<EmailLoginForm> createState() => _EmailLoginFormState();
}

class _EmailLoginFormState extends ConsumerState<EmailLoginForm> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _isLoading = false;

  /// Field errors from the server (e.g. a 403 for a rider/admin email) under their field.
  Map<String, dynamic> _fieldErrors = const {};

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _serverError(String field) {
    final errors = _fieldErrors[field];
    if (errors is List && errors.isNotEmpty) return errors.first.toString();
    return null;
  }

  Future<void> _login() async {
    setState(() => _fieldErrors = const {});
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);
    try {
      await ref
          .read(authProvider.notifier)
          .login(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );
    } catch (e) {
      final failure = Failure.fromException(e);
      if (!mounted) return;
      setState(() => _fieldErrors = failure.fieldErrors);
      _formKey.currentState!.validate();
      if (failure.fieldErrors.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fieldStyle = AppTextStyles.titleMedium.copyWith(
      color: AppColors.surface,
    );
    return Form(
      key: _formKey,
      child: Column(
        children: [
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            style: fieldStyle,
            cursorColor: AppColors.secondary,
            textInputAction: TextInputAction.next,
            validator: (v) => Validators.email(v) ?? _serverError('email'),
            decoration: partnerFieldDecoration(
              label: 'Email',
              icon: Icons.alternate_email_rounded,
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscure,
            style: fieldStyle,
            cursorColor: AppColors.secondary,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _login(),
            validator: (v) =>
                Validators.loginPassword(v) ?? _serverError('password'),
            decoration: partnerFieldDecoration(
              label: 'Password',
              icon: Icons.lock_outline_rounded,
              suffix: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.surface.withValues(alpha: 0.75),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.push(
                RoutePaths.forgotPassword,
                extra: _emailController.text.trim(),
              ),
              child: Text(
                'Forgot password?',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.secondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          PartnerGoldButton(
            label: 'Login with Email',
            icon: Icons.login_rounded,
            isLoading: _isLoading,
            onPressed: _login,
          ),
        ],
      ),
    );
  }
}
