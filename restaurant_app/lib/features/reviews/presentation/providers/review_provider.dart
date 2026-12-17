import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../data/datasources/review_remote_datasource.dart';
import '../../data/models/review_model.dart';

final reviewRemoteDataSourceProvider = Provider<ReviewRemoteDataSource>((ref) {
  return ReviewRemoteDataSource(ref.watch(dioProvider));
});

class ReviewListNotifier extends AsyncNotifier<List<ReviewModel>> {
  @override
  Future<List<ReviewModel>> build() async {
    final result = await ref.watch(reviewRemoteDataSourceProvider).getReviews();
    return result.items;
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final result = await ref.read(reviewRemoteDataSourceProvider).getReviews();
      return result.items;
    });
  }

  Future<void> reply(String reviewId, String replyText) async {
    final updated = await ref.read(reviewRemoteDataSourceProvider).replyToReview(reviewId, replyText);
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data([for (final review in current) if (review.id == reviewId) updated else review]);
  }
}

final reviewListProvider = AsyncNotifierProvider<ReviewListNotifier, List<ReviewModel>>(ReviewListNotifier.new);
