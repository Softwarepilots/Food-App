import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../../checkout/presentation/providers/address_provider.dart';
import '../../../checkout/presentation/providers/checkout_provider.dart';
import '../../../orders/presentation/providers/order_detail_provider.dart';
import '../../../orders/presentation/providers/order_list_provider.dart';
import '../../../restaurants/presentation/providers/restaurant_detail_provider.dart';
import '../../../restaurants/presentation/providers/restaurant_list_provider.dart';
import '../../../restaurants/presentation/providers/restaurant_repository_provider.dart';
import '../../data/datasources/auth_remote_datasource.dart';
import '../../data/datasources/firebase_phone_auth_datasource.dart';
import '../../data/models/auth_result_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../../home/presentation/providers/delivery_location_provider.dart';

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

final firebasePhoneAuthDataSourceProvider =
    Provider<FirebasePhoneAuthDataSource>((ref) {
      return FirebasePhoneAuthDataSource(FirebaseAuth.instance);
    });

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    remoteDataSource: ref.watch(authRemoteDataSourceProvider),
    firebaseDataSource: ref.watch(firebasePhoneAuthDataSourceProvider),
    storageService: ref.watch(secureStorageServiceProvider),
  );
});

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState extends Equatable {
  final AuthStatus status;
  final UserModel? user;

  const AuthState({required this.status, this.user});

  const AuthState.unknown() : this(status: AuthStatus.unknown);

  const AuthState.authenticated(UserModel user)
    : this(status: AuthStatus.authenticated, user: user);

  const AuthState.unauthenticated() : this(status: AuthStatus.unauthenticated);

  bool get isAuthenticated => status == AuthStatus.authenticated;

  @override
  List<Object?> get props => [status, user];
}

/// A startup failure that says nothing about the session: no connection, no answer in
/// [AppConstants.startupTimeout], or the server itself erroring.
bool _isOffline(Object e) =>
    e is TimeoutException ||
    e is NetworkException ||
    e is TimeoutAppException ||
    (e is ServerException && (e.statusCode ?? 500) >= 500);

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    _restoreSession();
    return const AuthState.unknown();
  }

  /// Holds the splash for at least [AppConstants.splashMinDuration] so the eagle intro
  /// plays in full: a saved session restores in milliseconds, which would only flash it.
  Future<void> _restoreSession() async {
    final minSplash = Future<void>.delayed(AppConstants.splashMinDuration);
    AuthState next;
    try {
      // One limit over everything, the phone's secure storage included: it can hang or
      // throw (keys lost after a reinstall or restore), and the splash must always end.
      next = await _savedSession().timeout(AppConstants.startupTimeout * 2);
    } catch (_) {
      next = const AuthState.unauthenticated();
    }
    await minSplash;
    state = next;
  }

  /// Where the saved session leads; [_restoreSession] guards it.
  Future<AuthState> _savedSession() async {
    final storage = ref.read(secureStorageServiceProvider);
    final token = await storage.accessToken;
    if (token == null) return const AuthState.unauthenticated();
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .getCurrentUser()
          .timeout(AppConstants.startupTimeout);
      return AuthState.authenticated(user);
    } catch (e) {
      if (_isOffline(e)) {
        // No signal or no answer in time: stay signed in with the saved account; screens
        // show their saved data until the server is back. With nothing saved yet, go to
        // the login screen but keep the tokens, so the next launch can restore them.
        final saved = ref.read(authRepositoryProvider).cachedCurrentUser();
        return saved != null
            ? AuthState.authenticated(saved)
            : const AuthState.unauthenticated();
      }
      // The server turned the session down (expired, revoked, account off): log out.
      await storage.clear();
      return const AuthState.unauthenticated();
    }
  }

  /// The terms version accepted on Phone Entry's agreement card, sent with the next #66
  /// sign-in so the server records it (migration 0013). Cleared once a login succeeds.
  String? _acceptedTermsVersion;

  void acceptTerms(String version) => _acceptedTermsVersion = version;

  /// Starts Firebase phone verification for [phoneNumber]. Resolves with a verification ID
  /// once the SMS has been sent, to pass to [verifyLoginCode]. On some Android devices
  /// Firebase can auto-verify without user input, completing the login immediately and
  /// calling [onAutoVerified] instead.
  Future<String> sendLoginCode({
    required String phoneNumber,
    required Future<void> Function(AuthResultModel result) onAutoVerified,
  }) => ref
      .read(authRepositoryProvider)
      .sendLoginCode(
        phoneNumber: phoneNumber,
        onAutoVerified: onAutoVerified,
        termsVersion: _acceptedTermsVersion,
      );

  /// #1: sends an OTP to a *new* number for the Edit Profile phone-change flow (#8).
  /// Returns whether this number has no name on file yet.
  Future<bool> requestOtp(String phoneNumber) =>
      ref.read(authRepositoryProvider).requestOtp(phoneNumber);

  Future<void> verifyLoginCode({
    required String verificationId,
    required String smsCode,
    String? fullName,
  }) async {
    final result = await ref
        .read(authRepositoryProvider)
        .verifyLoginCode(
          verificationId: verificationId,
          smsCode: smsCode,
          fullName: fullName,
          termsVersion: _acceptedTermsVersion,
        );
    _acceptedTermsVersion = null;
    // Also covers a session that expired on its own: nothing from the last user survives a new login.
    _resetUserState();
    state = AuthState.authenticated(result.user);
  }

  /// C8. Always ends logged out: the repository clears storage even when the server
  /// call fails (offline, 5xx), and the refresh token then just expires on its own.
  Future<void> logout() async {
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {
      // Logged out locally either way (C8 row 18).
    } finally {
      state = const AuthState.unauthenticated();
      _resetUserState();
    }
  }

  /// N20: drops everything tied to the signed-in customer, so the next person on this
  /// phone never sees the last one's cart, addresses, orders or favourites. Invalidated
  /// providers rebuild lazily, only when a screen reads them again.
  void _resetUserState() {
    ref
      ..invalidate(cartProvider)
      ..invalidate(checkoutProvider)
      ..invalidate(addressListProvider)
      ..invalidate(orderListProvider)
      ..invalidate(orderDetailProvider)
      ..invalidate(favoritesProvider)
      ..invalidate(restaurantListProvider)      ..invalidate(restaurantSearchProvider)
      ..invalidate(restaurantDetailProvider)
      ..invalidate(deliveryLocationProvider);
  }

  /// Called by the auth interceptor when the refresh token is rejected (expired,
  /// revoked or reused). Storage is already cleared; the router redirects to Phone Entry.
  void sessionExpired() {
    state = const AuthState.unauthenticated();
  }

  /// Firebase auto-verified the phone number before the user entered any code: tokens are
  /// already exchanged and saved, so this just syncs the auth state. Navigation to home
  /// follows automatically via the router's redirect logic.
  void completeAutoVerifiedLogin(AuthResultModel result) {
    _acceptedTermsVersion = null;
    _resetUserState();
    state = AuthState.authenticated(result.user);
  }

  Future<void> refreshCurrentUser() async {
    if (!state.isAuthenticated) return;
    final user = await ref.read(authRepositoryProvider).getCurrentUser();
    state = AuthState.authenticated(user);
  }

  Future<void> updateProfile({
    required String fullName,
    required String phoneNumber,
    String? otp,
  }) async {
    final user = await ref
        .read(authRepositoryProvider)
        .updateProfile(fullName: fullName, phoneNumber: phoneNumber, otp: otp);
    state = AuthState.authenticated(user);
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
