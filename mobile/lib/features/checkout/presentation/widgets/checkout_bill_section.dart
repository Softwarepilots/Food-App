import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../orders/presentation/widgets/bill_details_card.dart';
import '../providers/bill_quote_provider.dart';

/// Checkout's "Bill summary": the server's quote (#107) with every line, a thin
/// progress bar over the last bill while re-quoting, and the server's reason inline
/// when the cart can't be ordered (minimum order, out of area, no map pin, coupon).
class CheckoutBillSection extends ConsumerWidget {
  const CheckoutBillSection({super.key, required this.hasAddress});

  /// Without a delivery address there's no distance, so no bill yet.
  final bool hasAddress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quote = ref.watch(billQuoteProvider);
    final message = quote.errorMessage;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Bill summary', style: AppTextStyles.titleMedium),
          const SizedBox(height: 8),
          SizedBox(
            height: 2,
            child: quote.isLoading && quote.bill != null
                ? const LinearProgressIndicator(
                    color: AppColors.primary,
                    backgroundColor: AppColors.divider,
                  )
                : null,
          ),
          const SizedBox(height: 6),
          if (message != null) ...[
            _QuoteError(
              message: message,
              onRetry: quote.isRefusal
                  ? null
                  : () => ref.read(billQuoteProvider.notifier).refresh(),
            ),
            if (quote.bill != null) const SizedBox(height: 12),
          ],
          if (quote.bill != null)
            BillDetailsCard(bill: quote.bill!)
          else if (quote.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: LoadingIndicator(size: 24),
            )
          else if (!hasAddress)
            Text(
              'Choose a delivery address to see the delivery fee and total.',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

class _QuoteError extends StatelessWidget {
  const _QuoteError({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: AppColors.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.error),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
