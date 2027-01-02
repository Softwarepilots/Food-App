import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/datasources/restaurant_remote_datasource.dart';
import '../../data/models/restaurant_document_model.dart';
import '../../data/models/restaurant_model.dart';
import '../../data/models/schedule_model.dart';

final restaurantRemoteDataSourceProvider = Provider<RestaurantRemoteDataSource>((ref) {
  return RestaurantRemoteDataSource(ref.watch(dioProvider), cache: ref.watch(apiCacheProvider));
});

/// The owner app assumes a single managed restaurant — the first one
/// returned by `/restaurants/mine/`. Multi-restaurant owners aren't
/// supported yet; this is the seam to extend if that's ever needed.
class MyRestaurantNotifier extends AsyncNotifier<RestaurantModel?> {
  /// A restaurant that Setup created (#32) while one of its document uploads (#54) failed.
  /// Kept so "Register" retries only what's missing instead of hitting #32's 409 `conflict`.
  RestaurantModel? _pendingSetup;
  final Map<DocumentType, DocumentUpload> _uploaded = {};

  /// True after a failed Setup attempt that already registered the restaurant: only the
  /// documents are left, and changes to the restaurant fields won't be sent again.
  bool get hasPendingSetup => _pendingSetup != null;

  @override
  FutureOr<RestaurantModel?> build() {
    // Watching authProvider (not just reading it) is what makes this
    // provider automatically refetch the moment login/logout changes auth
    // state — without it, this only ever ran once at app startup (before
    // any token existed), and its stale unauthenticated result never
    // refreshed after a successful login, permanently misrouting the app
    // to the "create restaurant" setup screen even for owners who already
    // have one.
    final authState = ref.watch(authProvider);
    if (!authState.isAuthenticated) {
      _pendingSetup = null; // never carry one owner's half-finished Setup into another login
      _uploaded.clear();
      return null;
    }

    // The last saved reply opens Home straight away; the fresh one replaces it when it lands.
    final cached = ref.watch(restaurantRemoteDataSourceProvider).cachedMyRestaurants();
    return cachedThenFresh<RestaurantModel?>(
      ref,
      cached: cached == null || cached.isEmpty ? null : cached.first,
      // With nothing saved, the splash waits on this: give up after the same 8 s as the
      // session check so it shows Retry, instead of Dio's 35 s per try on a dead network.
      fetch: () => _fetch().timeout(
        AppConstants.startupTimeout,
        onTimeout: () => throw const TimeoutAppException(
          "Can't reach Garuda right now. Check your internet and tap Retry.",
        ),
      ),
      onFresh: (fresh) => state = AsyncValue.data(fresh),
    );
  }

  Future<RestaurantModel?> _fetch() async {
    final restaurants = await ref.read(restaurantRemoteDataSourceProvider).getMyRestaurants();
    return restaurants.isEmpty ? null : restaurants.first;
  }

  /// Pull-to-refresh: no loading state (the router would bounce to the splash), and a failed
  /// refresh keeps what's on screen.
  Future<void> refresh() async => state = await quietRefresh(state, _fetch);

  Future<void> createRestaurant({
    required String name,
    required String description,
    required String addressLine,
    required String city,
    required double latitude,
    required double longitude,
    required String panNumber,
    required String fssaiNumber,
    required String shopLicenseNumber,
    String? gstNumber,
    List<DocumentUpload> documents = const [],
  }) async {
    final dataSource = ref.read(restaurantRemoteDataSourceProvider);
    RestaurantModel? restaurant = _pendingSetup;
    if (restaurant == null) {
      try {
        restaurant = await dataSource.createRestaurant(
          name: name,
          description: description,
          addressLine: addressLine,
          city: city,
          latitude: latitude,
          longitude: longitude,
          panNumber: panNumber,
          fssaiNumber: fssaiNumber,
          shopLicenseNumber: shopLicenseNumber,
          gstNumber: gstNumber,
        );
      } on ServerException catch (e) {
        if (e.code != 'conflict') rethrow;
        // An earlier attempt was saved but its reply never arrived (timeout): carry on with
        // that restaurant, or the owner could never get past this 409 to send the documents.
        final mine = await dataSource.getMyRestaurants();
        if (mine.isEmpty) rethrow;
        restaurant = mine.first;
      }
    }
    _pendingSetup = restaurant;
    for (final doc in documents) {
      if (_uploaded[doc.type] == doc) continue; // already sent on an earlier attempt
      await dataSource.uploadDocument(restaurant.id, doc);
      _uploaded[doc.type] = doc;
    }
    _pendingSetup = null;
    _uploaded.clear();
    // Set last: the router leaves Setup as soon as a restaurant exists, so every upload
    // must be done before that happens.
    state = AsyncValue.data(restaurant);
  }

  Future<void> setAcceptingOrders(bool isAcceptingOrders) async {
    final current = state.value;
    if (current == null) return;
    final updated = await ref
        .read(restaurantRemoteDataSourceProvider)
        .updateStatus(restaurantId: current.id, isAcceptingOrders: isAcceptingOrders);
    state = AsyncValue.data(updated);
  }

  /// #72 from Settings → Restaurant location. Throws on failure (the screen shows it);
  /// state only changes once the server has saved the new pin.
  Future<void> updateLocation({
    required String addressLine,
    required String city,
    required double latitude,
    required double longitude,
  }) async {
    final current = state.value;
    if (current == null) return;
    final updated = await ref.read(restaurantRemoteDataSourceProvider).updateLocation(
          restaurantId: current.id,
          addressLine: addressLine,
          city: city,
          latitude: latitude,
          longitude: longitude,
        );
    state = AsyncValue.data(updated);
  }

  /// #106 from Settings → Delivery Radius; [km] null = no limit. Throws on failure; the
  /// restaurant is replaced by the server's copy only once it has saved.
  Future<void> updateDeliveryRadius(double? km) async {
    final current = state.value;
    if (current == null) return;
    final updated = await ref
        .read(restaurantRemoteDataSourceProvider)
        .updateDeliveryRadius(restaurantId: current.id, km: km);
    state = AsyncValue.data(updated);
  }

  /// #133 Busy Mode: stop new orders for [minutes] (null = back to normal now). Throws on
  /// failure; the server's copy replaces the restaurant once saved.
  Future<void> setBusy(int? minutes) => _pause({'busy_minutes'}, busyMinutes: minutes);

  /// #133 Temporary Closure until [until] (null = reopen now).
  Future<void> setClosedUntil(DateTime? until) => _pause({'closed_until'}, closedUntil: until);

  Future<void> _pause(Set<String> fields, {int? busyMinutes, DateTime? closedUntil}) async {
    final current = state.value;
    if (current == null) return;
    final updated = await ref
        .read(restaurantRemoteDataSourceProvider)
        .setPause(current.id, fields: fields, busyMinutes: busyMinutes, closedUntil: closedUntil);
    state = AsyncValue.data(updated);
  }
}

final myRestaurantProvider = AsyncNotifierProvider<MyRestaurantNotifier, RestaurantModel?>(MyRestaurantNotifier.new);

/// Business Hours (#128): meal slots + open weekdays. The last saved reply shows first.
class ScheduleNotifier extends FamilyAsyncNotifier<ScheduleModel, String> {
  @override
  FutureOr<ScheduleModel> build(String restaurantId) {
    final dataSource = ref.watch(restaurantRemoteDataSourceProvider);
    return cachedThenFresh(
      ref,
      cached: dataSource.cachedSchedule(restaurantId),
      fetch: () => dataSource.getSchedule(restaurantId),
      onFresh: (fresh) => state = AsyncValue.data(fresh),
    );
  }

  /// #129. Throws on failure (the screen shows it); state changes only once saved. The
  /// restaurant is refetched so Home's Open / Outside hours pill follows the new slots.
  Future<void> save(ScheduleModel schedule) async {
    final updated = await ref.read(restaurantRemoteDataSourceProvider).saveSchedule(arg, schedule);
    state = AsyncValue.data(updated);
    unawaited(ref.read(myRestaurantProvider.notifier).refresh());
  }
}

final scheduleProvider = AsyncNotifierProvider.family<ScheduleNotifier, ScheduleModel, String>(
  ScheduleNotifier.new,
);

/// Holiday Schedule + Special Timings (#130-#132), soonest first. Not cached: dates move on.
class SpecialDaysNotifier extends AutoDisposeFamilyAsyncNotifier<List<SpecialDayModel>, String> {
  @override
  Future<List<SpecialDayModel>> build(String restaurantId) =>
      ref.watch(restaurantRemoteDataSourceProvider).getSpecialDays(restaurantId);

  /// #131: add or replace a date. Throws on failure.
  Future<void> save(SpecialDayModel day) async {
    final saved = await ref.read(restaurantRemoteDataSourceProvider).saveSpecialDay(arg, day);
    final rest = [...?state.valueOrNull]..removeWhere((d) => d.day == saved.day);
    state = AsyncValue.data([...rest, saved]..sort((a, b) => a.day.compareTo(b.day)));
    unawaited(ref.read(myRestaurantProvider.notifier).refresh());
  }

  /// #132. Throws on failure.
  Future<void> remove(DateTime day) async {
    await ref.read(restaurantRemoteDataSourceProvider).deleteSpecialDay(arg, day);
    state = AsyncValue.data([...?state.valueOrNull]..removeWhere((d) => d.day == day));
    unawaited(ref.read(myRestaurantProvider.notifier).refresh());
  }
}

final specialDaysProvider =
    AsyncNotifierProvider.autoDispose.family<SpecialDaysNotifier, List<SpecialDayModel>, String>(
  SpecialDaysNotifier.new,
);

/// Profile → GST / Documents (#53): the owner's FSSAI / PAN / GSTIN rows and their admin
/// review status. Their `file_url`s expire within minutes, so this is never cached past
/// the page (autoDispose).
final restaurantDocumentsProvider = FutureProvider.autoDispose.family<List<RestaurantDocumentModel>, String>(
  (ref, restaurantId) => ref.watch(restaurantRemoteDataSourceProvider).getDocuments(restaurantId),
);
