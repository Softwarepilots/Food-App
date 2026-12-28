import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/providers/core_providers.dart';
import '../../data/datasources/auth_remote_datasource.dart';
import '../../data/datasources/firebase_phone_auth_datasource.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

final firebasePhoneAuthDataSourceProvider = Provider<FirebasePhoneAuthDataSource>((ref) {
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

  /// #4 email + password (the Email tab on Login); the router moves on once the state flips.
  Future<void> login({required String email, required String password}) async {
    final result = await ref.read(authRepositoryProvider).login(email: email, password: password);
    state = AuthState.authenticated(result.user);
  }

  /// #66 with a Firebase ID token (after OTP, or Android auto-verification). [fullName]
  /// and [gender] only when registering; the router moves on once the state flips.
  Future<void> signInWithIdToken({
    required String idToken,
    String? fullName,
    String? gender,
    String? termsVersion,
  }) async {
    final result = await ref
        .read(authRepositoryProvider)
        .signIn(idToken: idToken, fullName: fullName, gender: gender, termsVersion: termsVersion);
    state = AuthState.authenticated(result.user);
  }

  /// #8: Profile → Owner details.
  Future<void> updateProfile({required String fullName, String? gender}) async {
    final user = await ref.read(authRepositoryProvider).updateProfile(fullName: fullName, gender: gender);
    state = AuthState.authenticated(user);
  }

  /// Always ends up logged out: the repository clears storage even when the server
  /// call fails (offline, 5xx), so the UI must follow it rather than stay "signed in".
  Future<void> logout() async {
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {
      // The refresh token just expires on its own if the server never heard about it.
    } finally {
      state = const AuthState.unauthenticated();
    }
  }

  /// Called by the auth interceptor when the refresh token is rejected (expired,
  /// revoked or reused). Storage is already cleared; the router redirects to Login.
  void sessionExpired() {
    state = const AuthState.unauthenticated();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
