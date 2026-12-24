import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../providers/wallet_provider.dart';

/// Optional payout UPI ID (#119), alongside the bank account. Shows the saved ID with
/// Change / Remove, or a one-field form when there is none or the owner is changing it.
class UpiIdSection extends ConsumerStatefulWidget {
  const UpiIdSection({super.key});

  @override
  ConsumerState<UpiIdSection> createState() => _UpiIdSectionState();
}

class _UpiIdSectionState extends ConsumerState<UpiIdSection> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();
  bool _editing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _edited(String _) {
    if (ref.read(upiFormProvider).failure != null) {
      ref.read(upiFormProvider.notifier).clearFailure();
    }
  }

  Future<void> _save(String? value) async {
    FocusScope.of(context).unfocus();
    if (value != null && !_formKey.currentState!.validate()) return;
    final saved = await ref.read(upiFormProvider.notifier).save(value);
    if (!saved || !mounted) return;
    setState(() => _editing = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(value == null ? 'UPI ID removed' : 'UPI ID saved'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final upi = ref.watch(upiIdProvider);
    final form = ref.watch(upiFormProvider);
    final hasFieldErrors = form.failure?.fieldErrors.isNotEmpty ?? false;

    final Widget content;
    if (upi.isLoading && !upi.hasValue) {
      content = const LoadingIndicator(size: 22);
    } else if (upi.hasError && !upi.hasValue) {
      content = Row(
        children: [
          Expanded(
            child: Text(
              Failure.fromException(upi.error!).message,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
            ),
          ),
          TextButton(
            onPressed: () => ref.invalidate(upiIdProvider),
            child: const Text('Retry'),
          ),
        ],
      );
    } else {
      final saved = upi.valueOrNull;
      if (saved != null && !_editing) {
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.qr_code_rounded, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    saved,
                    key: const Key('upi-saved'),
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (form.failure != null) ...[
              const SizedBox(height: 8),
              Text(
                form.failure!.message,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Change',
                    variant: AppButtonVariant.outlined,
                    onPressed: form.isSaving
                        ? null
                        : () {
                            _controller.text = saved;
                            setState(() => _editing = true);
                          },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    label: 'Remove',
                    variant: AppButtonVariant.text,
                    isLoading: form.isSaving,
                    onPressed: () => _save(null),
                  ),
                ),
              ],
            ),
          ],
        );
      } else {
        content = Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('upi-id'),
                controller: _controller,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: [LengthLimitingTextInputFormatter(320)],
                onChanged: _edited,
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Enter your UPI ID'
                    : Validators.upiId(v),
                decoration: InputDecoration(
                  labelText: 'UPI ID',
                  hintText: 'name@okaxis',
                  errorText: form.fieldError('upi_id'),
                ),
              ),
              if (form.failure != null && !hasFieldErrors) ...[
                const SizedBox(height: 8),
                Text(
                  form.failure!.message,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.error,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              AppButton(
                label: 'Save UPI ID',
                isLoading: form.isSaving,
                onPressed: () => _save(_controller.text.trim()),
              ),
              if (saved != null) ...[
                const SizedBox(height: 8),
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.text,
                  onPressed: form.isSaving
                      ? null
                      : () => setState(() => _editing = false),
                ),
              ],
            ],
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('UPI ID (optional)', style: AppTextStyles.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Add a UPI ID if you would like Garuda to pay you by UPI instead of a bank '
          'transfer.',
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        content,
      ],
    );
  }
}
