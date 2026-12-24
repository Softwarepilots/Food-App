import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/bank_account_model.dart';
import '../providers/wallet_provider.dart';

/// Add or replace the payout bank account (#104). Checked here with the server's own rules
/// first; anything the server still rejects shows under the field it names.
class BankAccountForm extends ConsumerStatefulWidget {
  /// Called after a successful save.
  final VoidCallback onSaved;

  /// Shown only when an account already exists (the owner is replacing it).
  final VoidCallback? onCancel;

  const BankAccountForm({super.key, required this.onSaved, this.onCancel});

  @override
  ConsumerState<BankAccountForm> createState() => _BankAccountFormState();
}

class _BankAccountFormState extends ConsumerState<BankAccountForm> {
  final _formKey = GlobalKey<FormState>();
  final _holderController = TextEditingController();
  final _accountController = TextEditingController();
  final _accountAgainController = TextEditingController();
  final _ifscController = TextEditingController();
  final _bankController = TextEditingController();

  @override
  void dispose() {
    _holderController.dispose();
    _accountController.dispose();
    _accountAgainController.dispose();
    _ifscController.dispose();
    _bankController.dispose();
    super.dispose();
  }

  /// A server field error goes stale as soon as the owner edits.
  void _edited(String _) {
    if (ref.read(bankAccountFormProvider).failure != null) {
      ref.read(bankAccountFormProvider.notifier).clearFailure();
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final saved = await ref
        .read(bankAccountFormProvider.notifier)
        .save(
          BankAccountInput(
            accountHolderName: _holderController.text,
            accountNumber: _accountController.text,
            ifscCode: _ifscController.text,
            bankName: _bankController.text,
          ),
        );
    if (saved && mounted) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bankAccountFormProvider);
    final hasFieldErrors = state.failure?.fieldErrors.isNotEmpty ?? false;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Enter the account your restaurant earnings should be paid to.',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('bank-holder'),
            controller: _holderController,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(100)],
            onChanged: _edited,
            validator: (v) =>
                Validators.required(v, fieldName: 'Account holder name'),
            decoration: InputDecoration(
              labelText: 'Account holder name',
              errorText: state.fieldError('account_holder_name'),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('bank-account'),
            controller: _accountController,
            keyboardType: TextInputType.number,
            enableSuggestions: false,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(18),
            ],
            onChanged: _edited,
            validator: Validators.bankAccountNumber,
            decoration: InputDecoration(
              labelText: 'Bank account number',
              errorText: state.fieldError('account_number'),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('bank-account-again'),
            controller: _accountAgainController,
            keyboardType: TextInputType.number,
            enableSuggestions: false,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(18),
            ],
            validator: (v) =>
                Validators.confirmBankAccountNumber(v, _accountController.text),
            decoration: const InputDecoration(
              labelText: 'Confirm bank account number',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('bank-ifsc'),
            controller: _ifscController,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [LengthLimitingTextInputFormatter(11)],
            onChanged: _edited,
            validator: Validators.ifsc,
            decoration: InputDecoration(
              labelText: 'IFSC code',
              hintText: 'SBIN0001234',
              errorText: state.fieldError('ifsc_code'),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('bank-name'),
            controller: _bankController,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(100)],
            onChanged: _edited,
            decoration: InputDecoration(
              labelText: 'Bank name (optional)',
              errorText: state.fieldError('bank_name'),
            ),
          ),
          if (state.failure != null && !hasFieldErrors) ...[
            const SizedBox(height: 12),
            Text(
              state.failure!.message,
              key: const Key('bank-form-error'),
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
            ),
          ],
          const SizedBox(height: 20),
          AppButton(
            label: 'Save bank account',
            onPressed: _save,
            isLoading: state.isSaving,
          ),
          if (widget.onCancel != null) ...[
            const SizedBox(height: 8),
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.text,
              onPressed: state.isSaving ? null : widget.onCancel,
            ),
          ],
        ],
      ),
    );
  }
}
