import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/datasources/restaurant_remote_datasource.dart';
import '../../data/models/business_hours_model.dart';
import '../../data/models/restaurant_document_model.dart';
import '../../data/models/restaurant_model.dart';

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
}

final myRestaurantProvider = AsyncNotifierProvider<MyRestaurantNotifier, RestaurantModel?>(MyRestaurantNotifier.new);

class BusinessHoursNotifier extends FamilyAsyncNotifier<List<BusinessHoursEntry>, String> {
  @override
  FutureOr<List<BusinessHoursEntry>> build(String restaurantId) {
    final dataSource = ref.watch(restaurantRemoteDataSourceProvider);
    return cachedThenFresh(
      ref,
      cached: dataSource.cachedBusinessHours(restaurantId),
      fetch: () => dataSource.getBusinessHours(restaurantId),
      onFresh: (fresh) => state = AsyncValue.data(fresh),
    );
  }

  Future<void> save(List<BusinessHoursEntry> entries) async {
    final updated = await ref.read(restaurantRemoteDataSourceProvider).updateBusinessHours(arg, entries);
    state = AsyncValue.data(updated);
  }
}

final businessHoursProvider = AsyncNotifierProvider.family<BusinessHoursNotifier, List<BusinessHoursEntry>, String>(
  BusinessHoursNotifier.new,
);

/// Profile → GST / Documents (#53): the owner's FSSAI / PAN / GSTIN rows and their admin
/// review status. Their `file_url`s expire within minutes, so this is never cached past
/// the page (autoDispose).
final restaurantDocumentsProvider = FutureProvider.autoDispose.family<List<RestaurantDocumentModel>, String>(
  (ref, restaurantId) => ref.watch(restaurantRemoteDataSourceProvider).getDocuments(restaurantId),
);
