import '../../domain/repositories/banner_repository.dart';
import '../datasources/banner_remote_datasource.dart';
import '../models/banner_model.dart';

class BannerRepositoryImpl implements BannerRepository {
  final BannerRemoteDataSource _remoteDataSource;

  BannerRepositoryImpl(this._remoteDataSource);

  @override
  Future<List<BannerModel>> getBanners() => _remoteDataSource.getBanners();

  @override
  List<BannerModel>? cachedBanners() => _remoteDataSource.cachedBanners();
}
