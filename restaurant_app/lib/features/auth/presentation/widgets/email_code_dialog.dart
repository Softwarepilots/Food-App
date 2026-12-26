import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';

/// Asks for the 6-digit code emailed to [email]. [onSubmit] checks it, and its error stays
/// in the dialog so the owner can retype. True once a code was accepted.
Future<bool> showEmailCodeDialog(
  BuildContext context, {
  required String email,
  required Future<void> Function(String code) onSubmit,
}) async {
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _EmailCodeDialog(email: email, onSubmit: onSubmit),
  );
  return accepted ?? false;
}

class _EmailCodeDialog extends StatefulWidget {
  const _EmailCodeDialog({required this.email, required this.onSubmit});

  final String email;
  final Future<void> Function(String code) onSubmit;

  @override
  State<_EmailCodeDialog> createState() => _EmailCodeDialogState();
}

class _EmailCodeDialogState extends State<_EmailCodeDialog> {
  final _controller = TextEditingController();
  bool _isChecking = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _controller.text.trim();
    final invalid = Validators.resetCode(code);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _isChecking = true;
      _error = null;
    });
    try {
      await widget.onSubmit(code);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isChecking = false;
        _error = Failure.fromException(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Verify your email', style: AppTextStyles.titleMedium),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Enter the 6-digit code we sent to ${widget.email}.',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(labelText: 'Code', errorText: _error, errorMaxLines: 3),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isChecking ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _isChecking ? null : _submit,
          child: _isChecking
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Verify'),
        ),
      ],
    );
  }
}
