import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../providers/bank_account_provider.dart';
import 'profile_sheet.dart';
import 'upi_id_form.dart';

/// Bank Account: where earnings are paid (#60), plus the optional UPI ID (#120). The server
/// locks the bank account once the Pilot is verified, so verified Pilots are pointed to
/// Support instead of a form that would fail; the UPI ID stays editable.
class BankAccountForm extends ConsumerStatefulWidget {
  final bool isVerified;

  const BankAccountForm({super.key, required this.isVerified});

  @override
  ConsumerState<BankAccountForm> createState() => _BankAccountFormState();
}

class _BankAccountFormState extends ConsumerState<BankAccountForm> {
  final _formKey = GlobalKey<FormState>();
  final _accountController = TextEditingController();
  final _accountAgainController = TextEditingController();
  final _ifscController = TextEditingController();

  // Same rules as Setup (and the server's BankAccountIn).
  static final _accountPattern = RegExp(r'^[0-9]{9,18}$');
  static final _ifscPattern = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');

  @override
  void dispose() {
    _accountController.dispose();
    _accountAgainController.dispose();
    _ifscController.dispose();
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final saved = await ref
        .read(bankAccountProvider.notifier)
        .save(
          accountNumber: _accountController.text.trim(),
          ifscCode: _ifscController.text.trim().toUpperCase(),
        );
    if (saved && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Bank account updated')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isVerified) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ProfileDetailLine(
            label: 'Payouts',
            value: 'Trip pay for every delivered order',
          ),
          Text(
            'Your bank account is locked after verification to keep your earnings safe. '
            'Contact Support to change it.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 20),
          AppButton(
            label: 'Contact Support',
            icon: Icons.headset_mic_outlined,
            onPressed: () {
              Navigator.of(context).pop();
              context.go(RoutePaths.support);
            },
          ),
          // The UPI ID isn't locked by verification, so it stays editable here.
          const _Separator(),
          const UpiIdForm(),
        ],
      );
    }

    final state = ref.watch(bankAccountProvider);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Enter the account your earnings should be paid to.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _accountController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(18),
            ],
            enableSuggestions: false,
            validator: (v) =>
                _required(v) ??
                (_accountPattern.hasMatch(v!.trim())
                    ? null
                    : 'Enter 9 to 18 digits'),
            decoration: const InputDecoration(labelText: 'Bank account number'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _accountAgainController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(18),
            ],
            enableSuggestions: false,
            // Nothing else can catch a mistyped account number before money goes to it.
            validator: (v) =>
                _required(v) ??
                (v!.trim() == _accountController.text.trim()
                    ? null
                    : "The account numbers don't match"),
            decoration: const InputDecoration(
              labelText: 'Confirm bank account number',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _ifscController,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [LengthLimitingTextInputFormatter(11)],
            validator: (v) =>
                _required(v) ??
                (_ifscPattern.hasMatch(v!.trim().toUpperCase())
                    ? null
                    : 'For example: SBIN0001234'),
            decoration: const InputDecoration(
              labelText: 'IFSC code',
              hintText: 'SBIN0001234',
            ),
          ),
          if (state.failure != null) ...[
            const SizedBox(height: 12),
            Text(
              state.failure!.message,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
            ),
          ],
          const SizedBox(height: 20),
          AppButton(
            label: 'Save bank account',
            onPressed: _save,
            isLoading: state.isSaving,
          ),
          const _Separator(),
          // Its own form: saving the UPI ID must not require re-entering the bank account.
          const UpiIdForm(),
        ],
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 20),
    child: Divider(height: 1, color: AppColors.divider),
  );
}
