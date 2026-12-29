import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/menu_remote_datasource.dart';
import '../../data/models/food_model.dart';

final menuRemoteDataSourceProvider = Provider<MenuRemoteDataSource>((ref) {
  return MenuRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

class MenuNotifier extends FamilyAsyncNotifier<List<FoodModel>, String> {
  @override
  FutureOr<List<FoodModel>> build(String restaurantId) {
    final dataSource = ref.watch(menuRemoteDataSourceProvider);
    return cachedThenFresh(
      ref,
      cached: dataSource.cachedFoods(restaurantId),
      fetch: () => dataSource.getFoods(restaurantId),
      onFresh: (fresh) => state = AsyncValue.data(fresh),
    );
  }

  Future<void> refresh() async {
    // Keep the dishes on screen during a pull-to-refresh (its own spinner shows); only a
    // retry from the error view needs the full-screen loader.
    if (!state.hasValue) state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(menuRemoteDataSourceProvider).getFoods(arg),
    );
  }

  Future<void> toggleAvailability(String foodId, bool isAvailable) async {
    final current = state.value;
    if (current == null) return;
    // Optimistic update, then reconcile with the server response.
    state = AsyncValue.data([
      for (final food in current)
        if (food.id == foodId)
          food.copyWith(isAvailable: isAvailable)
        else
          food,
    ]);
    try {
      final updated = await ref
          .read(menuRemoteDataSourceProvider)
          .setAvailability(
            restaurantId: arg,
            foodId: foodId,
            isAvailable: isAvailable,
          );
      final latest = state.value;
      if (latest == null) return;
      state = AsyncValue.data([
        for (final food in latest)
          if (food.id == foodId) updated else food,
      ]);
    } catch (_) {
      final latest = state.value;
      if (latest == null) return;
      state = AsyncValue.data([
        for (final food in latest)
          if (food.id == foodId)
            food.copyWith(isAvailable: !isAvailable)
          else
            food,
      ]);
      rethrow;
    }
  }

  Future<void> addFood({
    required String name,
    required double basePrice,
    required String foodType,
    String description = '',
  }) async {
    final created = await ref
        .read(menuRemoteDataSourceProvider)
        .createFood(
          restaurantId: arg,
          name: name,
          basePrice: basePrice,
          foodType: foodType,
          description: description,
        );
    final current = state.value ?? [];
    state = AsyncValue.data([...current, created]);
  }

  /// #126: saves an edited dish and swaps the returned dish into the list.
  Future<void> updateFood({
    required String foodId,
    required String name,
    required double basePrice,
    required String foodType,
    String description = '',
  }) async {
    final updated = await ref
        .read(menuRemoteDataSourceProvider)
        .updateFood(
          restaurantId: arg,
          foodId: foodId,
          name: name,
          basePrice: basePrice,
          foodType: foodType,
          description: description,
        );
    final current = state.value ?? [];
    state = AsyncValue.data([
      for (final food in current) food.id == updated.id ? updated : food,
    ]);
  }

  /// #85: uploads a dish photo and swaps the returned dish into the list.
  Future<void> uploadImage(
    String foodId,
    List<int> bytes,
    String filename,
  ) async {
    final updated = await ref
        .read(menuRemoteDataSourceProvider)
        .uploadImage(
          restaurantId: arg,
          foodId: foodId,
          bytes: bytes,
          filename: filename,
        );
    final current = state.value ?? [];
    state = AsyncValue.data([
      for (final food in current) food.id == updated.id ? updated : food,
    ]);
  }
}

final menuProvider =
    AsyncNotifierProvider.family<MenuNotifier, List<FoodModel>, String>(
      MenuNotifier.new,
    );

/// Menu Management's Veg / Non-Veg tabs and search box. Vegan dishes count as veg (see
/// [FoodModel.isVeg]); egg and non-veg go under Non-Veg. Search is a case-insensitive
/// substring match on the dish name.
List<FoodModel> filterMenu(
  List<FoodModel> foods, {
  required bool veg,
  String query = '',
}) {
  final q = query.trim().toLowerCase();
  return [
    for (final food in foods)
      if (food.isVeg == veg &&
          (q.isEmpty || food.name.toLowerCase().contains(q)))
        food,
  ];
}

/// The Type choices on Add / Edit Dish for the tab it was opened from: the Veg tab only
/// offers veg and vegan, the Non-Veg tab non-veg and egg (the same split as [filterMenu]).
List<String> foodTypesFor({required bool veg}) =>
    veg ? const ['veg', 'vegan'] : const ['non_veg', 'egg'];

/// Dish price on Add / Edit Dish: whole rupees, 1 to 9999 (digits only, so no letters,
/// symbols or decimals). Returns the error text, or null when the price is fine.
String? validateDishPrice(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return 'Required';
  if (!RegExp(r'^[0-9]{1,4}$').hasMatch(text)) {
    return 'Whole rupees only, up to 4 digits';
  }
  return int.parse(text) < 1 ? 'Price must be more than 0' : null;
}
