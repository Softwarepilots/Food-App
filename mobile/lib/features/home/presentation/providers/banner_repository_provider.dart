import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/banner_remote_datasource.dart';
import '../../data/models/banner_model.dart';
import '../../data/repositories/banner_repository_impl.dart';
import '../../domain/repositories/banner_repository.dart';

final bannerRemoteDataSourceProvider = Provider<BannerRemoteDataSource>((ref) {
  return BannerRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

final bannerRepositoryProvider = Provider<BannerRepository>((ref) {
  return BannerRepositoryImpl(ref.watch(bannerRemoteDataSourceProvider));
});

/// The Home carousel: the last saved banners first, then the fresh ones.
final bannersProvider = StreamProvider<List<BannerModel>>((ref) {
  final repository = ref.watch(bannerRepositoryProvider);
  return cachedStream(repository.cachedBanners(), repository.getBanners);
});
