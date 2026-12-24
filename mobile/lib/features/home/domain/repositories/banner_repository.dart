import '../../data/models/banner_model.dart';

abstract class BannerRepository {
  Future<List<BannerModel>> getBanners();

  /// The last saved banners; null when nothing is saved.
  List<BannerModel>? cachedBanners();
}
