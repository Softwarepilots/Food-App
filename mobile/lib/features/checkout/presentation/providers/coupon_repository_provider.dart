import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../data/datasources/coupon_remote_datasource.dart';
import '../../data/models/coupon_model.dart';
import '../../data/repositories/coupon_repository_impl.dart';
import '../../domain/repositories/coupon_repository.dart';

final couponRemoteDataSourceProvider = Provider<CouponRemoteDataSource>((ref) {
  return CouponRemoteDataSource(ref.watch(dioProvider));
});

final couponRepositoryProvider = Provider<CouponRepository>((ref) {
  return CouponRepositoryImpl(ref.watch(couponRemoteDataSourceProvider));
});

/// The offers listed in Checkout's coupon sheet for the cart's restaurant: platform
/// coupons plus that restaurant's own (#53). Auto-disposed so reopening the sheet
/// later shows fresh offers.
final availableCouponsProvider = FutureProvider.autoDispose
    .family<List<CouponModel>, String>((ref, restaurantId) {
      return ref
          .watch(couponRepositoryProvider)
          .getCoupons(restaurantId: restaurantId);
    });

/// Home → Offers (#121): every live coupon. Auto-disposed so each visit is fresh.
final liveOffersProvider = FutureProvider.autoDispose<List<CouponModel>>((ref) {
  return ref.watch(couponRepositoryProvider).getOffers();
});
