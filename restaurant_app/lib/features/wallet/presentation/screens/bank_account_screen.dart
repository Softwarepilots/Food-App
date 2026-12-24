import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../providers/wallet_provider.dart';
import '../widgets/bank_account_details.dart';
import '../widgets/bank_account_form.dart';

/// Bank Details: the saved payout account (#103, masked) or, when there is none or the owner
/// wants to replace it, the form (#104). The full number is never shown back, so replacing
/// it means typing the whole number again.
class BankAccountScreen extends ConsumerStatefulWidget {
  const BankAccountScreen({super.key});

  @override
  ConsumerState<BankAccountScreen> createState() => _BankAccountScreenState();
}

class _BankAccountScreenState extends ConsumerState<BankAccountScreen> {
  bool _editing = false;

  void _onSaved() {
    setState(() => _editing = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Bank account saved')));
  }

  @override
  Widget build(BuildContext context) {
    final bank = ref.watch(bankAccountProvider);

    final Widget body;
    if (bank.isLoading && !bank.hasValue) {
      body = const LoadingIndicator();
    } else if (bank.hasError && !bank.hasValue) {
      body = ErrorView(
        failure: Failure.fromException(bank.error!),
        onRetry: () => ref.invalidate(bankAccountProvider),
      );
    } else {
      final account = bank.valueOrNull;
      body = RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(bankAccountProvider);
          await ref.read(bankAccountProvider.future).catchError((_) => null);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            if (account != null) ...[
              BankAccountDetails(account: account),
              const SizedBox(height: 16),
            ],
            if (account == null || _editing)
              BankAccountForm(
                onSaved: _onSaved,
                onCancel: account == null
                    ? null
                    : () => setState(() => _editing = false),
              )
            else ...[
              Text(
                'Payouts for your delivered orders go to this account.',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              AppButton(
                label: 'Change bank account',
                icon: Icons.edit_outlined,
                variant: AppButtonVariant.outlined,
                onPressed: () => setState(() => _editing = true),
              ),
            ],
          ],
        ),
      );
    }

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Bank Details'),
      body: body,
    );
  }
}
