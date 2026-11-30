import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/validators.dart';

/// Asks for the code #1 sent to the new phone number. Pops with the code, or null on Cancel.
class PhoneOtpDialog extends StatefulWidget {
  final String phoneNumber;

  const PhoneOtpDialog({super.key, required this.phoneNumber});

  @override
  State<PhoneOtpDialog> createState() => _PhoneOtpDialogState();
}

class _PhoneOtpDialogState extends State<PhoneOtpDialog> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_formKey.currentState!.validate()) {
      Navigator.of(context).pop(_otpController.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Verify new number'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Enter the code sent to ${widget.phoneNumber}.'),
            const SizedBox(height: 16),
            TextFormField(
              controller: _otpController,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: AppConstants.otpLength,
              decoration: const InputDecoration(
                labelText: 'OTP',
                counterText: '',
              ),
              validator: (v) =>
                  Validators.otp(v, length: AppConstants.otpLength),
              onFieldSubmitted: (_) => _confirm(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _confirm, child: const Text('Verify')),
      ],
    );
  }
}
