import '../../domain/repositories/coupon_repository.dart';
import '../datasources/coupon_remote_datasource.dart';
import '../models/coupon_model.dart';

class CouponRepositoryImpl implements CouponRepository {
  final CouponRemoteDataSource _remoteDataSource;

  CouponRepositoryImpl(this._remoteDataSource);

  @override
  Future<List<CouponModel>> getCoupons({String? restaurantId}) =>
      _remoteDataSource.getCoupons(restaurantId: restaurantId);

  @override
  Future<List<CouponModel>> getOffers() => _remoteDataSource.getOffers();

  @override
  Future<CouponValidationResult> validate({
    required String code,
    required double subtotal,
    String? restaurantId,
  }) {
    return _remoteDataSource.validate(
      code: code,
      subtotal: subtotal,
      restaurantId: restaurantId,
    );
  }
}
