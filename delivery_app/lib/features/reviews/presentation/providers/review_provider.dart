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
    final result = await ref.watch(reviewRemoteDataSourceProvider).getMyReviews();
    return result.items;
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final result = await ref.read(reviewRemoteDataSourceProvider).getMyReviews();
      return result.items;
    });
  }
}

final reviewListProvider = AsyncNotifierProvider<ReviewListNotifier, List<ReviewModel>>(ReviewListNotifier.new);
