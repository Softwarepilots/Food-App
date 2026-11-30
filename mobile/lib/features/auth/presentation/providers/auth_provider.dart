import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../../data/models/user_model.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(ref.watch(dioProvider));
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    remoteDataSource: ref.watch(authRemoteDataSourceProvider),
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

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    _restoreSession();
    return const AuthState.unknown();
  }

  Future<void> _restoreSession() async {
    final storage = ref.read(secureStorageServiceProvider);
    final token = await storage.accessToken;
    if (token == null) {
      state = const AuthState.unauthenticated();
      return;
    }
    try {
      final user = await ref.read(authRepositoryProvider).getCurrentUser();
      state = AuthState.authenticated(user);
    } catch (_) {
      await storage.clear();
      state = const AuthState.unauthenticated();
    }
  }

  /// Sends a login/registration OTP to [phoneNumber]. Returns whether this
  /// number has no name on file yet.
  Future<bool> requestOtp(String phoneNumber) =>
      ref.read(authRepositoryProvider).requestOtp(phoneNumber);

  Future<void> verifyOtp({
    required String phoneNumber,
    required String otp,
    String? fullName,
  }) async {
    final result = await ref
        .read(authRepositoryProvider)
        .verifyOtp(phoneNumber: phoneNumber, otp: otp, fullName: fullName);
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
      ..invalidate(restaurantListProvider)
      ..invalidate(restaurantDetailProvider);
  }

  /// Called by the auth interceptor when the refresh token is rejected (expired,
  /// revoked or reused). Storage is already cleared; the router redirects to Phone Entry.
  void sessionExpired() {
    state = const AuthState.unauthenticated();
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
