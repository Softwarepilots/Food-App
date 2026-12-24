import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/datasources/partner_remote_datasource.dart';
import '../../data/models/partner_profile_model.dart';

final partnerRemoteDataSourceProvider = Provider<PartnerRemoteDataSource>((ref) {
  return PartnerRemoteDataSource(ref.watch(dioProvider), cache: ref.watch(apiCacheProvider));
});

/// Gates access to the main app on whether the logged-in delivery partner has
/// created their profile yet (analogous to the restaurant-owner app's
/// "has a restaurant been set up" gate).
class MyPartnerProfileNotifier extends AsyncNotifier<PartnerProfileModel?> {
  @override
  FutureOr<PartnerProfileModel?> build() {
    // Watching authProvider (not just reading it) means this refetches
    // automatically whenever login/logout changes auth state.
    final authState = ref.watch(authProvider);
    if (!authState.isAuthenticated) return null;

    // The last saved profile opens Home straight away; the fresh one replaces it when it lands.
    return cachedThenFresh<PartnerProfileModel?>(
      ref,
      cached: _withContact(ref.read(partnerRemoteDataSourceProvider).cachedProfile()),
      fetch: _load,
      onFresh: (fresh) => state = AsyncValue.data(fresh),
    );
  }

  Future<PartnerProfileModel?> _load() async =>
      _withContact(await ref.read(partnerRemoteDataSourceProvider).getProfile());

  PartnerProfileModel? _withContact(PartnerProfileModel? profile) {
    final user = ref.read(authProvider).user;
    if (profile == null || user == null) return profile;
    return profile.withContact(fullName: user.fullName, phoneNumber: user.phoneNumber);
  }

  Future<void> refresh() async {
    // Keep the old profile while reloading, so the router doesn't flash Splash (N2).
    state = const AsyncLoading<PartnerProfileModel?>().copyWithPrevious(state);
    state = await AsyncValue.guard(_load);
  }

  /// Last step of Setup: the bank account (#60), then the profile (#38). The documents are
  /// already uploaded by then, and the server refuses the profile while any are missing.
  Future<void> createProfile({
    required String vehicleType,
    required String vehicleNumber,
    required String licenseNumber,
    required String accountNumber,
    required String ifscCode,
  }) async {
    final dataSource = ref.read(partnerRemoteDataSourceProvider);
    await dataSource.saveBankAccount(accountNumber: accountNumber, ifscCode: ifscCode);
    PartnerProfileModel? profile;
    try {
      profile = await dataSource.createProfile(
        vehicleType: vehicleType,
        vehicleNumber: vehicleNumber,
        licenseNumber: licenseNumber,
      );
    } on ServerException catch (e) {
      if (e.code != 'conflict') rethrow;
      // An earlier attempt was saved but its reply never arrived (timeout): use that profile.
      profile = await dataSource.getProfile();
      if (profile == null) rethrow;
    }
    state = AsyncValue.data(_withContact(profile));
  }

  /// Shows the UPI ID #120 just saved without refetching the whole profile.
  void applyUpiId(String? upiId) {
    final profile = state.valueOrNull;
    if (profile == null) return;
    state = AsyncValue.data(profile.withUpiId(upiId));
  }

  Future<void> goOnline() async {
    final profile = await ref.read(partnerRemoteDataSourceProvider).updateStatus('online');
    state = AsyncValue.data(_withContact(profile));
  }

  Future<void> goOffline() async {
    final profile = await ref.read(partnerRemoteDataSourceProvider).updateStatus('offline');
    state = AsyncValue.data(_withContact(profile));
  }
}

final myPartnerProfileProvider = AsyncNotifierProvider<MyPartnerProfileNotifier, PartnerProfileModel?>(
  MyPartnerProfileNotifier.new,
);
