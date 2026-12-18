import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/review_model.dart';
import '../providers/review_provider.dart';

class ReviewsScreen extends ConsumerWidget {
  const ReviewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewsAsync = ref.watch(reviewListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Reviews')),
      body: reviewsAsync.when(
        loading: () => const LoadingIndicator(),
        error: (error, _) => ErrorView(
          failure: Failure.fromException(error),
          onRetry: () => ref.read(reviewListProvider.notifier).refresh(),
        ),
        data: (reviews) {
          if (reviews.isEmpty) {
            return const EmptyView(
              title: 'No reviews yet',
              message: 'Customer reviews will show up here after they order.',
              icon: Icons.reviews_outlined,
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.read(reviewListProvider.notifier).refresh(),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: reviews.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _ReviewCard(review: reviews[index]),
            ),
          );
        },
      ),
    );
  }
}

class _StarRow extends StatelessWidget {
  final int rating;
  final double size;

  const _StarRow({required this.rating, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 1; i <= 5; i++)
          Icon(
            i <= rating ? Icons.star_rounded : Icons.star_border_rounded,
            size: size,
            color: AppColors.ratingGold,
          ),
      ],
    );
  }
}

class _ReviewCard extends ConsumerStatefulWidget {
  final ReviewModel review;

  const _ReviewCard({required this.review});

  @override
  ConsumerState<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<_ReviewCard> {
  bool _isReplying = false;
  bool _isSubmitting = false;
  late final _replyController = TextEditingController(text: widget.review.restaurantReply);

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _submitReply() async {
    setState(() => _isSubmitting = true);
    try {
      await ref.read(reviewListProvider.notifier).reply(widget.review.id, _replyController.text.trim());
      if (mounted) setState(() => _isReplying = false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = widget.review;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(review.customerName, style: AppTextStyles.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Text(Formatters.date(review.createdAt), style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _StarRow(rating: review.rating),
              const SizedBox(width: 8),
              if (review.orderNumber.isNotEmpty)
                Text('#${review.orderNumber}', style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
            ],
          ),
          if (review.comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(review.comment, style: AppTextStyles.bodyMedium),
          ],
          if (review.deliveryPartnerName != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.two_wheeler_outlined, size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${review.deliveryPartnerName} rated ${review.deliveryRating ?? '-'}/5 for delivery',
                    style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          ],
          if (review.restaurantReply.isNotEmpty && !_isReplying) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.chipBackground, borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your reply', style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(review.restaurantReply, style: AppTextStyles.bodySmall),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (_isReplying)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _replyController,
                  maxLines: 3,
                  decoration: const InputDecoration(hintText: 'Write a reply to this customer...'),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isSubmitting ? null : () => setState(() => _isReplying = false),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      onPressed: _isSubmitting ? null : _submitReply,
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Send'),
                    ),
                  ],
                ),
              ],
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => setState(() => _isReplying = true),
                icon: Icon(review.restaurantReply.isEmpty ? Icons.reply : Icons.edit_outlined, size: 16),
                label: Text(review.restaurantReply.isEmpty ? 'Reply' : 'Edit reply'),
              ),
            ),
        ],
      ),
    );
  }
}
