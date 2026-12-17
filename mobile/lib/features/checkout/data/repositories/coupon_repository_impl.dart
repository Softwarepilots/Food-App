import '../../domain/repositories/coupon_repository.dart';
import '../datasources/coupon_remote_datasource.dart';
import '../models/coupon_model.dart';

class CouponRepositoryImpl implements CouponRepository {
  final CouponRemoteDataSource _remoteDataSource;

  CouponRepositoryImpl(this._remoteDataSource);

  @override
  Future<List<CouponModel>> getActiveCoupons() =>
      _remoteDataSource.getActiveCoupons();

  @override
  Future<CouponValidationResult> validateCoupon({
    required String code,
    required double subtotal,
  }) {
    return _remoteDataSource.validateCoupon(code: code, subtotal: subtotal);
  }
}
