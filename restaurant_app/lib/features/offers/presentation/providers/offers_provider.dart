import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/datasources/offer_remote_datasource.dart';
import '../../data/models/coupon_model.dart';

final offerRemoteDataSourceProvider = Provider<OfferRemoteDataSource>((ref) {
  return OfferRemoteDataSource(ref.watch(dioProvider));
});

/// The signed-in owner's restaurant id; offers always belong to it.
Future<String> _restaurantId(Ref ref) async {
  final restaurant = await ref.read(myRestaurantProvider.future);
  if (restaurant == null) {
    // The router keeps owners without a restaurant on Setup, so this is only a guard.
    throw const ServerException(
      'Set up your restaurant first.',
      code: 'not_found',
    );
  }
  return restaurant.id;
}

class OffersState extends Equatable {
  final List<CouponModel> coupons;
  final bool isLoading;

  /// False until the first load finishes, so the screen can tell "loading" from "empty".
  final bool hasLoaded;
  final Failure? failure;

  /// Offers whose on/off switch is being saved; their switches are disabled meanwhile.
  final Set<String> updatingIds;

  const OffersState({
    this.coupons = const [],
    this.isLoading = false,
    this.hasLoaded = false,
    this.failure,
    this.updatingIds = const {},
  });

  OffersState copyWith({
    List<CouponModel>? coupons,
    bool? isLoading,
    bool? hasLoaded,
    Failure? failure,
    Set<String>? updatingIds,
    bool clearFailure = false,
  }) {
    return OffersState(
      coupons: coupons ?? this.coupons,
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      failure: clearFailure ? null : (failure ?? this.failure),
      updatingIds: updatingIds ?? this.updatingIds,
    );
  }

  @override
  List<Object?> get props => [
    coupons,
    isLoading,
    hasLoaded,
    failure,
    updatingIds,
  ];
}

/// Discount Coupons (#99, #101). autoDispose, so opening the page always shows fresh
/// usage counts and Create Offer can simply invalidate it.
class OffersNotifier extends AutoDisposeNotifier<OffersState> {
  @override
  OffersState build() {
    Future.microtask(load);
    return const OffersState(isLoading: true);
  }

  /// Keeps the old list on a failed refresh; the screen shows the failure in a SnackBar.
  Future<void> load() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final id = await _restaurantId(ref);
      final coupons = await ref
          .read(offerRemoteDataSourceProvider)
          .getCoupons(id);
      state = state.copyWith(
        coupons: coupons,
        isLoading: false,
        hasLoaded: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  /// #101. The switch moves at once and goes back if the server refuses; throws so the
  /// screen can say why.
  Future<void> setActive(String couponId, bool isActive) async {
    final before = state.coupons;
    state = state.copyWith(
      coupons: [
        for (final c in before)
          if (c.id == couponId) c.copyWith(isActive: isActive) else c,
      ],
      updatingIds: {...state.updatingIds, couponId},
    );
    try {
      final id = await _restaurantId(ref);
      final updated = await ref
          .read(offerRemoteDataSourceProvider)
          .setActive(id, couponId, isActive: isActive);
      state = state.copyWith(
        coupons: [
          for (final c in state.coupons)
            if (c.id == couponId) updated else c,
        ],
      );
    } catch (_) {
      state = state.copyWith(
        coupons: [
          for (final c in state.coupons)
            if (c.id == couponId)
              before.firstWhere((b) => b.id == couponId)
            else
              c,
        ],
      );
      rethrow;
    } finally {
      state = state.copyWith(
        updatingIds: {...state.updatingIds}..remove(couponId),
      );
    }
  }
}

final offersProvider =
    NotifierProvider.autoDispose<OffersNotifier, OffersState>(
      OffersNotifier.new,
    );
