import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/providers/core_providers.dart';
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
      if (!user.isAdmin) {
        await minSplash;
        await logout();
        return;
      }
      await minSplash;
      state = AuthState.authenticated(user);
    } catch (_) {
      await storage.clear();
      await minSplash;
      state = const AuthState.unauthenticated();
    }
  }

  /// The server refuses non-admin accounts with 403 before issuing tokens
  /// (#4 with `role: admin`), so there is nothing to clean up here.
  Future<void> login({required String email, required String password}) async {
    final result = await ref
        .read(authRepositoryProvider)
        .login(email: email, password: password);
    state = AuthState.authenticated(result.user);
  }

  Future<void> logout() async {
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {
      // Storage is cleared either way; the refresh token expires on its own if the server never heard.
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
