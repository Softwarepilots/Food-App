import '../../data/models/food_model.dart';

abstract class MenuRepository {
  Future<RestaurantMenuModel> getRestaurantMenu(String restaurantId);

  /// The last saved menu, shown while the fresh one loads; null when nothing is saved.
  RestaurantMenuModel? cachedRestaurantMenu(String restaurantId);

  Future<List<FoodReviewModel>> getFoodReviews(String foodId);

  Future<FoodReviewModel> submitFoodReview({required String foodId, required int rating, String? comment});
}
