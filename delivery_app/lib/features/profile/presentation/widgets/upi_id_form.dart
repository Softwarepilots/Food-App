import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../providers/partner_provider.dart';
import '../providers/upi_id_provider.dart';

/// Optional UPI ID for weekly payouts (#120), under the bank account. Leaving it empty
/// removes it, so Garuda pays the bank account.
class UpiIdForm extends ConsumerStatefulWidget {
  const UpiIdForm({super.key});

  @override
  ConsumerState<UpiIdForm> createState() => _UpiIdFormState();
}

class _UpiIdFormState extends ConsumerState<UpiIdForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  /// Same rule as the server's `upi_id` CHECK (name@bank).
  static final upiPattern = RegExp(
    r'^[A-Za-z0-9._-]{2,256}@[A-Za-z][A-Za-z0-9]{1,63}$',
  );

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(myPartnerProfileProvider).valueOrNull?.upiId ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final removing = _controller.text.trim().isEmpty;
    final saved = await ref.read(upiIdProvider.notifier).save(_controller.text);
    if (saved && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(removing ? 'UPI ID removed' : 'UPI ID saved')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(upiIdProvider);
    final serverError = state.failure?.fieldErrors['upi_id'];

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('UPI ID (optional)', style: AppTextStyles.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Weekly payouts can be sent to your UPI ID instead of your bank account.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('upi-id-field'),
            controller: _controller,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
              LengthLimitingTextInputFormatter(320),
            ],
            validator: (v) {
              final value = v?.trim() ?? '';
              if (value.isEmpty) return null;
              return upiPattern.hasMatch(value)
                  ? null
                  : 'For example: name@okaxis';
            },
            decoration: InputDecoration(
              labelText: 'UPI ID',
              hintText: 'name@okaxis',
              errorText: serverError is List && serverError.isNotEmpty
                  ? serverError.first.toString()
                  : null,
            ),
          ),
          if (state.failure != null && serverError == null) ...[
            const SizedBox(height: 12),
            Text(
              state.failure!.message,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
            ),
          ],
          const SizedBox(height: 16),
          AppButton(
            label: 'Save UPI ID',
            onPressed: _save,
            isLoading: state.isSaving,
          ),
        ],
      ),
    );
  }
}
