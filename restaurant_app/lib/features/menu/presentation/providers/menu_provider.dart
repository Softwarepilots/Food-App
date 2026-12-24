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
  }) async {
    final created = await ref
        .read(menuRemoteDataSourceProvider)
        .createFood(
          restaurantId: arg,
          name: name,
          basePrice: basePrice,
          foodType: foodType,
        );
    final current = state.value ?? [];
    state = AsyncValue.data([...current, created]);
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
