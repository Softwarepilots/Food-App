import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../restaurants/data/models/restaurant_admin_model.dart';
import '../../../restaurants/presentation/providers/restaurant_admin_provider.dart';
import '../../data/datasources/banner_admin_remote_datasource.dart';
import '../../data/models/banner_model.dart';

final bannerAdminRemoteDataSourceProvider =
    Provider<BannerAdminRemoteDataSource>((ref) {
      return BannerAdminRemoteDataSource(
        ref.watch(dioProvider),
        cache: ref.watch(apiCacheProvider),
      );
    });

class BannerAdminListState extends Equatable {
  final List<BannerModel> banners;
  final bool isLoading;
  final Failure? failure;

  const BannerAdminListState({
    this.banners = const [],
    this.isLoading = false,
    this.failure,
  });

  BannerAdminListState copyWith({
    List<BannerModel>? banners,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return BannerAdminListState(
      banners: banners ?? this.banners,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [banners, isLoading, failure];
}

class BannerAdminListNotifier extends Notifier<BannerAdminListState> {
  @override
  BannerAdminListState build() {
    Future.microtask(refresh);
    // The last saved list shows at once; the screen keeps it while the fresh one loads.
    final cached = ref
        .read(bannerAdminRemoteDataSourceProvider)
        .cachedBanners()
        ?.items;
    return BannerAdminListState(
      banners: [...?cached]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      isLoading: true,
    );
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final result = await ref
          .read(bannerAdminRemoteDataSourceProvider)
          .getBanners();
      final sorted = [...result.items]
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      state = state.copyWith(banners: sorted, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  Future<void> create(Map<String, dynamic> body) async {
    await ref.read(bannerAdminRemoteDataSourceProvider).create(body);
    await refresh();
  }

  Future<void> update(String bannerId, Map<String, dynamic> body) async {
    final updated = await ref
        .read(bannerAdminRemoteDataSourceProvider)
        .update(bannerId, body);
    state = state.copyWith(
      banners: [
        for (final b in state.banners)
          if (b.id == updated.id) updated else b,
      ],
    );
  }

  Future<void> setActive(BannerModel banner, bool isActive) =>
      update(banner.id, {'is_active': isActive});

  Future<void> delete(String bannerId) async {
    await ref.read(bannerAdminRemoteDataSourceProvider).delete(bannerId);
    state = state.copyWith(
      banners: [
        for (final b in state.banners)
          if (b.id != bannerId) b,
      ],
    );
  }
}

final bannerAdminListProvider =
    NotifierProvider<BannerAdminListNotifier, BannerAdminListState>(
      BannerAdminListNotifier.new,
    );

/// The banner form's "opens a restaurant" choices: only live ones (approved and active),
/// the same rule the server checks. One page of up to 100 via #45.
/// ponytail: past 100 restaurants this picker needs paging or a search.
final bannerLinkRestaurantsProvider = FutureProvider.autoDispose<List<RestaurantAdminModel>>((ref) async {
  final result = await ref
      .read(restaurantAdminRemoteDataSourceProvider)
      .getRestaurants(pageSize: AppConstants.maxPageSize);
  return result.items.where((r) => r.approvalStatus == 'approved' && r.isActive).toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});
