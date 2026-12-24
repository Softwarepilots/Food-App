import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/payout_models.dart';
import '../providers/payouts_provider.dart';
import 'payout_shared_widgets.dart';

/// "Record cash deposit" (riders) or "Adjustment" (anyone) → #114. Pops `true` once saved.
class WalletEntryDialog extends ConsumerStatefulWidget {
  final WalletBalanceModel row;
  final WalletEntryKind kind;

  const WalletEntryDialog({super.key, required this.row, required this.kind});

  @override
  ConsumerState<WalletEntryDialog> createState() => _WalletEntryDialogState();
}

class _WalletEntryDialogState extends ConsumerState<WalletEntryDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  Map<String, List<String>> _clientErrors = const {};
  Failure? _serverFailure;
  bool _isSaving = false;

  bool get _isDeposit => widget.kind == WalletEntryKind.cashDeposit;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amount.text.trim());
    final errors = validateWalletEntry(
      kind: widget.kind,
      amount: amount,
      note: _note.text,
    );
    setState(() {
      _clientErrors = errors;
      _serverFailure = null;
    });
    if (errors.isNotEmpty) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(walletBalancesProvider.notifier)
          .addEntry(
            row: widget.row,
            kind: widget.kind,
            amount: amount!,
            note: _note.text,
          );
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
    final errors = _clientErrors.isNotEmpty
        ? _clientErrors
        : fieldErrorsOf(_serverFailure);
    final otherErrors = [
      for (final entry in errors.entries)
        if (entry.key != 'amount' && entry.key != 'note') ...entry.value,
    ];

    return AlertDialog(
      title: Text(_isDeposit ? 'Record cash deposit' : 'Adjustment'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.row.name, style: AppTextStyles.titleMedium),
              const SizedBox(height: 4),
              Text(
                _isDeposit
                    ? 'The cash this rider handed over to Garuda. It reduces what they owe.'
                    : 'Positive: Garuda owes them more (e.g. a bonus or refund). '
                          'Negative: they owe Garuda (e.g. a penalty).',
                style: AppTextStyles.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('entry-amount'),
                controller: _amount,
                enabled: !_isSaving,
                keyboardType: TextInputType.numberWithOptions(
                  decimal: true,
                  signed: !_isDeposit,
                ),
                decoration: InputDecoration(
                  labelText: _isDeposit ? 'Cash received' : 'Amount (+ or −)',
                  prefixText: '₹ ',
                  errorText: joinErrors(errors['amount']),
                  errorMaxLines: 3,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('entry-note'),
                controller: _note,
                enabled: !_isSaving,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: _isDeposit ? 'Note (optional)' : 'Reason',
                  errorText: joinErrors(errors['note']),
                  errorMaxLines: 3,
                ),
              ),
              for (final message in otherErrors) FormErrorLine(message),
              if (_serverFailure != null && errors.isEmpty)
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
          width: 180,
          child: AppButton(
            label: _isDeposit ? 'Record' : 'Save',
            isLoading: _isSaving,
            onPressed: _submit,
          ),
        ),
      ],
    );
  }
}
