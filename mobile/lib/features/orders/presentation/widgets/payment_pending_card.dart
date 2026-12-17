import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../providers/order_detail_provider.dart';
import '../providers/payment_provider.dart';

/// Shown on an online order's detail screen while it's unpaid — lets the customer
/// finish or retry Razorpay Checkout without leaving Order Detail.
class PaymentPendingCard extends ConsumerStatefulWidget {
  final String orderId;
  final bool failed;

  const PaymentPendingCard({
    super.key,
    required this.orderId,
    this.failed = false,
  });

  @override
  ConsumerState<PaymentPendingCard> createState() => _PaymentPendingCardState();
}

class _PaymentPendingCardState extends ConsumerState<PaymentPendingCard> {
  bool _isPaying = false;

  Future<void> _retry() async {
    setState(() => _isPaying = true);
    try {
      final result = await ref
          .read(orderDetailProvider(widget.orderId).notifier)
          .retryPayment();
      if (!mounted) return;
      final message = switch (result.outcome) {
        PaymentAttemptOutcome.paid => 'Payment successful!',
        PaymentAttemptOutcome.cancelled => 'Payment cancelled.',
        PaymentAttemptOutcome.failed =>
          result.message ?? 'Payment failed. Please try again.',
      };
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      final failure = Failure.fromException(e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.chipBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                widget.failed ? Icons.error_outline : Icons.pending_outlined,
                color: widget.failed ? AppColors.error : AppColors.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                widget.failed ? 'Payment failed' : 'Payment pending',
                style: AppTextStyles.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.failed
                ? 'Your last payment attempt didn\'t go through. Please try again.'
                : 'Finish paying online so the restaurant can start preparing your order.',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: widget.failed ? 'Retry Payment' : 'Complete Payment',
            isLoading: _isPaying,
            onPressed: _isPaying ? null : _retry,
          ),
        ],
      ),
    );
  }
}
