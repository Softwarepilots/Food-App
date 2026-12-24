import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/coupon_admin_remote_datasource.dart';
import '../../data/models/coupon_model.dart';

final couponAdminRemoteDataSourceProvider =
    Provider<CouponAdminRemoteDataSource>((ref) {
      return CouponAdminRemoteDataSource(
        ref.watch(dioProvider),
        cache: ref.watch(apiCacheProvider),
      );
    });

class CouponAdminListState extends Equatable {
  final List<CouponModel> coupons;
  final bool isLoading;
  final Failure? failure;

  const CouponAdminListState({
    this.coupons = const [],
    this.isLoading = false,
    this.failure,
  });

  CouponAdminListState copyWith({
    List<CouponModel>? coupons,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return CouponAdminListState(
      coupons: coupons ?? this.coupons,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [coupons, isLoading, failure];
}

class CouponAdminListNotifier extends Notifier<CouponAdminListState> {
  @override
  CouponAdminListState build() {
    Future.microtask(refresh);
    // The last saved list shows at once; the screen keeps it while the fresh one loads.
    return CouponAdminListState(
      coupons:
          ref
              .read(couponAdminRemoteDataSourceProvider)
              .cachedCoupons()
              ?.items ??
          const [],
      isLoading: true,
    );
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final result = await ref
          .read(couponAdminRemoteDataSourceProvider)
          .getCoupons();
      state = state.copyWith(coupons: result.items, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  Future<void> create(Map<String, dynamic> body) async {
    final created = await ref
        .read(couponAdminRemoteDataSourceProvider)
        .create(body);
    state = state.copyWith(coupons: [created, ...state.coupons]);
  }

  Future<void> update(String couponId, Map<String, dynamic> body) async {
    final updated = await ref
        .read(couponAdminRemoteDataSourceProvider)
        .update(couponId, body);
    state = state.copyWith(
      coupons: [
        for (final c in state.coupons)
          if (c.id == updated.id) updated else c,
      ],
    );
  }

  Future<void> setActive(CouponModel coupon, bool isActive) =>
      update(coupon.id, {'is_active': isActive});
}

final couponAdminListProvider =
    NotifierProvider<CouponAdminListNotifier, CouponAdminListState>(
      CouponAdminListNotifier.new,
    );
