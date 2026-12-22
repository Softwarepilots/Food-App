import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../restaurants/data/models/restaurant_admin_model.dart';
import '../../../restaurants/presentation/providers/restaurant_admin_provider.dart';
import '../../data/datasources/food_menu_admin_remote_datasource.dart';
import '../../data/models/food_menu_model.dart';

final foodMenuAdminRemoteDataSourceProvider = Provider<FoodMenuAdminRemoteDataSource>((ref) {
  return FoodMenuAdminRemoteDataSource(ref.watch(dioProvider));
});

/// A12 picker: every restaurant (any approval status), one page of up to 100 via #45.
/// ponytail: past 100 restaurants the picker needs paging or a server-side search.
final foodMenuRestaurantsProvider = FutureProvider.autoDispose<List<RestaurantAdminModel>>((ref) async {
  final result = await ref
      .read(restaurantAdminRemoteDataSourceProvider)
      .getRestaurants(pageSize: AppConstants.maxPageSize);
  return [...result.items]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});

/// A picked photo waiting to be uploaded with a dish save.
class PickedImage {
  final Uint8List bytes;
  final String filename;
  final String contentType;

  const PickedImage({required this.bytes, required this.filename, required this.contentType});

  static String contentTypeFor(String? extension) => switch (extension?.toLowerCase()) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    _ => 'image/jpeg',
  };
}

class FoodMenuState extends Equatable {
  final FoodMenuModel? menu;
  final bool isLoading;
  final Failure? failure;

  const FoodMenuState({this.menu, this.isLoading = false, this.failure});

  FoodMenuState copyWith({FoodMenuModel? menu, bool? isLoading, Failure? failure, bool clearFailure = false}) {
    return FoodMenuState(
      menu: menu ?? this.menu,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [menu, isLoading, failure];
}

/// One restaurant's menu (A12). Writes throw to the screen, which shows a SnackBar and
/// keeps the loaded menu.
class FoodMenuNotifier extends AutoDisposeFamilyNotifier<FoodMenuState, String> {
  FoodMenuAdminRemoteDataSource get _ds => ref.read(foodMenuAdminRemoteDataSourceProvider);

  @override
  FoodMenuState build(String restaurantId) {
    Future.microtask(refresh);
    return const FoodMenuState(isLoading: true);
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final menu = await _ds.getMenu(arg);
      state = state.copyWith(menu: menu, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, failure: Failure.fromException(e));
    }
  }

  void _put(AdminFoodModel food) {
    final menu = state.menu;
    if (menu == null) return;
    final exists = menu.foods.any((f) => f.id == food.id);
    state = state.copyWith(
      menu: menu.copyWith(
        foods: exists ? [for (final f in menu.foods) f.id == food.id ? food : f] : [...menu.foods, food],
      ),
    );
  }

  /// Creates (no `foodId`) or edits a dish, then uploads its photo if one was picked.
  /// If the photo upload fails the dish is still saved; the error is rethrown so the
  /// admin can retry the photo from the dish card.
  Future<void> saveFood({String? foodId, required Map<String, dynamic> body, PickedImage? image}) async {
    var food = foodId == null ? await _ds.createFood(arg, body) : await _ds.updateFood(foodId, body);
    _put(food);
    if (image != null) {
      food = await _ds.uploadImage(food.id, image.bytes, image.filename, image.contentType);
      _put(food);
    }
  }

  Future<void> uploadImage(String foodId, PickedImage image) async {
    _put(await _ds.uploadImage(foodId, image.bytes, image.filename, image.contentType));
  }

  Future<void> setAvailable(AdminFoodModel food, bool value) async {
    _put(await _ds.updateFood(food.id, {'is_available': value}));
  }

  Future<void> deleteFood(String foodId) async {
    await _ds.deleteFood(foodId);
    final menu = state.menu;
    if (menu == null) return;
    state = state.copyWith(
      menu: menu.copyWith(
        foods: [
          for (final f in menu.foods)
            if (f.id != foodId) f,
        ],
      ),
    );
  }

  Future<MenuCategoryModel> createCategory(String name) async {
    final category = await _ds.createCategory(arg, name);
    final menu = state.menu;
    if (menu != null) {
      state = state.copyWith(menu: menu.copyWith(categories: [...menu.categories, category]));
    }
    return category;
  }
}

final foodMenuProvider = NotifierProvider.autoDispose.family<FoodMenuNotifier, FoodMenuState, String>(
  FoodMenuNotifier.new,
);
