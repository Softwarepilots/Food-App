import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/payout_models.dart';
import '../providers/payouts_provider.dart';
import 'payout_details.dart';
import 'payout_shared_widgets.dart';

/// "Mark paid" → #117. Only records a payment the admin already made by UPI/bank outside the
/// app; it can't be undone. Pops `true` once saved.
class MarkPaidDialog extends ConsumerStatefulWidget {
  final PayoutStatementModel statement;

  const MarkPaidDialog({super.key, required this.statement});

  @override
  ConsumerState<MarkPaidDialog> createState() => _MarkPaidDialogState();
}

class _MarkPaidDialogState extends ConsumerState<MarkPaidDialog> {
  final _reference = TextEditingController();
  String? _clientError;
  Failure? _serverFailure;
  bool _isSaving = false;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final error = validatePaymentReference(_reference.text);
    setState(() {
      _clientError = error;
      _serverFailure = null;
    });
    if (error != null) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(payoutStatementsProvider.notifier)
          .markPaid(widget.statement.id, _reference.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _serverFailure = Failure.fromException(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.statement;
    final serverErrors = fieldErrorsOf(_serverFailure);
    final referenceError =
        _clientError ?? joinErrors(serverErrors['reference']);
    final otherErrors = [
      for (final entry in serverErrors.entries)
        if (entry.key != 'reference') ...entry.value,
    ];

    return AlertDialog(
      title: const Text('Mark paid'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${Formatters.currency(s.amount)} to ${s.name}',
                style: AppTextStyles.titleMedium,
              ),
              Text(
                '${s.party.label} · week ending ${Formatters.date(s.weekEnding)}',
                style: AppTextStyles.bodySmall,
              ),
              const SizedBox(height: 12),
              PayoutDetails(payoutTo: s.payoutTo),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This only records a payment you have already made outside the app '
                        '(UPI or bank transfer). Garuda doesn\'t send any money. '
                        'It can\'t be undone.',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('paid-reference'),
                controller: _reference,
                enabled: !_isSaving,
                maxLength: 60,
                decoration: InputDecoration(
                  labelText: 'UPI / bank transaction reference',
                  errorText: referenceError,
                  errorMaxLines: 3,
                ),
              ),
              for (final message in otherErrors) FormErrorLine(message),
              if (_serverFailure != null && serverErrors.isEmpty)
                FormErrorLine(_serverFailure!.message),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        // The theme's buttons have an infinite minimum width, so the button gets a fixed one.
        SizedBox(
          width: 200,
          child: AppButton(
            label: 'Mark paid',
            isLoading: _isSaving,
            onPressed: _submit,
          ),
        ),
      ],
    );
  }
}
