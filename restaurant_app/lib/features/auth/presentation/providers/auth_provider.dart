import 'package:equatable/equatable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/providers/core_providers.dart';
import '../../data/datasources/auth_remote_datasource.dart';
import '../../data/datasources/firebase_phone_auth_datasource.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(ref.watch(dioProvider));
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
    final storage = ref.read(secureStorageServiceProvider);
    final token = await storage.accessToken;
    if (token == null) {
      await minSplash;
      state = const AuthState.unauthenticated();
      return;
    }
    try {
      final user = await ref.read(authRepositoryProvider).getCurrentUser();
      await minSplash;
      state = AuthState.authenticated(user);
    } catch (_) {
      await storage.clear();
      await minSplash;
      state = const AuthState.unauthenticated();
    }
  }

  /// #4 email + password (the Email tab on Login); the router moves on once the state flips.
  Future<void> login({required String email, required String password, String? emailCode}) async {
    final result = await ref
        .read(authRepositoryProvider)
        .login(email: email, password: password, emailCode: emailCode);
    state = AuthState.authenticated(result.user);
  }

  /// #66 with a Firebase ID token (after OTP, or Android auto-verification). [fullName]
  /// and [gender] only when registering; the router moves on once the state flips.
  Future<void> signInWithIdToken({
    required String idToken,
    String? fullName,
    String? gender,
    String? email,
    String? password,
    String? emailCode,
  }) async {
    final result = await ref.read(authRepositoryProvider).signIn(
          idToken: idToken,
          fullName: fullName,
          gender: gender,
          email: email,
          password: password,
          emailCode: emailCode,
        );
    state = AuthState.authenticated(result.user);
  }

  /// #121 / #122: Register proves the email before the phone OTP.
  Future<void> requestEmailCode(String email) => ref.read(authRepositoryProvider).requestEmailCode(email);

  Future<void> verifyEmailCode({required String email, required String code}) =>
      ref.read(authRepositoryProvider).verifyEmailCode(email: email, code: code);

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
