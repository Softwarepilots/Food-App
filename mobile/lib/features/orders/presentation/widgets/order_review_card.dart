import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../menu/presentation/widgets/star_rating_input.dart';
import '../../data/models/order_model.dart';
import '../providers/order_detail_provider.dart';

/// Shown on a delivered order's detail screen — lets the customer rate the
/// restaurant and, if a rider handled this order, the delivery separately.
/// Once the order carries a [review] (from the server, #26/#28), it shows that
/// instead, so a rated order never asks again.
class OrderReviewCard extends ConsumerStatefulWidget {
  final String orderId;
  final String? deliveryPartnerName;
  final OrderReviewModel? review;

  const OrderReviewCard({
    super.key,
    required this.orderId,
    this.deliveryPartnerName,
    this.review,
  });

  @override
  ConsumerState<OrderReviewCard> createState() => _OrderReviewCardState();
}

class _OrderReviewCardState extends ConsumerState<OrderReviewCard> {
  int _rating = 0;
  int _deliveryRating = 0;
  final _commentController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tap a star to rate the restaurant')),
      );
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      await ref
          .read(orderDetailProvider(widget.orderId).notifier)
          .submitReview(
            rating: _rating,
            comment: _commentController.text.trim(),
            deliveryRating:
                widget.deliveryPartnerName != null && _deliveryRating > 0
                ? _deliveryRating
                : null,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thanks for your feedback!')),
      );
    } catch (e) {
      if (!mounted) return;
      final failure = Failure.fromException(e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = widget.review;
    if (review != null) {
      return _SubmittedReview(
        review: review,
        deliveryPartnerName: widget.deliveryPartnerName,
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.chipBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Rate your order', style: AppTextStyles.titleMedium),
          const SizedBox(height: 10),
          Text(
            'Food & restaurant',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          StarRatingInput(
            rating: _rating,
            onChanged: (v) => setState(() => _rating = v),
          ),
          if (widget.deliveryPartnerName != null) ...[
            const SizedBox(height: 12),
            Text(
              'Delivery by ${widget.deliveryPartnerName}',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            StarRatingInput(
              rating: _deliveryRating,
              onChanged: (v) => setState(() => _deliveryRating = v),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _commentController,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Share your thoughts (optional)',
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _isSubmitting ? null : _submit,
              child: Text(_isSubmitting ? 'Submitting...' : 'Submit'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The saved review, read-only: "Your rating" with the stars and comment the customer gave.
class _SubmittedReview extends StatelessWidget {
  final OrderReviewModel review;
  final String? deliveryPartnerName;

  const _SubmittedReview({required this.review, this.deliveryPartnerName});

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyles.bodySmall.copyWith(
      color: AppColors.textSecondary,
    );
    final comment = review.comment?.trim() ?? '';
    return Container(
      width: double.infinity,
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
              const Icon(
                Icons.check_circle,
                color: AppColors.success,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text('Your rating', style: AppTextStyles.titleMedium),
            ],
          ),
          const SizedBox(height: 10),
          Text('Food & restaurant', style: muted),
          _Stars(value: review.rating),
          if (review.deliveryRating != null) ...[
            const SizedBox(height: 8),
            Text(
              deliveryPartnerName != null
                  ? 'Delivery by $deliveryPartnerName'
                  : 'Delivery',
              style: muted,
            ),
            _Stars(value: review.deliveryRating!),
          ],
          if (comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('"$comment"', style: AppTextStyles.bodyMedium),
          ],
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  final int value;

  const _Stars({required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= value ? Icons.star_rounded : Icons.star_border_rounded,
            size: 22,
            color: i <= value ? AppColors.secondary : AppColors.textDisabled,
          ),
      ],
    );
  }
}
