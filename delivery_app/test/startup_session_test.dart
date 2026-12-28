import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/core/providers/core_providers.dart';
import 'package:garuda_delivery/core/storage/secure_storage_service.dart';
import 'package:garuda_delivery/features/auth/data/models/user_model.dart';
import 'package:garuda_delivery/features/auth/domain/repositories/auth_repository.dart';
import 'package:garuda_delivery/features/auth/presentation/providers/auth_provider.dart';

/// A saved session; records whether startup logged it out.
class _SavedSession extends SecureStorageService {
  bool cleared = false;

  @override
  Future<String?> get accessToken async => 'saved-access';

  @override
  Future<void> clear() async => cleared = true;
}

/// Phone storage that can't be read (keys lost after a reinstall or restore).
class _BrokenStorage extends SecureStorageService {
  @override
  Future<String?> get accessToken async => throw Exception('BAD_DECRYPT');
}

/// #7 fails with [error]; [saved] is the account kept on the phone.
class _Repo implements AuthRepository {
  _Repo(this.error, this.saved);

  final AppException error;
  final UserModel? saved;

  @override
  Future<UserModel> getCurrentUser() async => throw error;

  @override
  UserModel? cachedCurrentUser() => saved;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _user = UserModel.fromJson({
  'id': 'u-1',
  'full_name': 'Saved User',
  'phone_number': '+919876543210',
  'role': 'delivery_partner',
  'created_at': '2026-12-01T00:00:00Z',
});

/// Starts the app's auth and waits past the splash minimum for it to settle.
Future<(AuthState, _SavedSession)> _start(
  AppException error,
  UserModel? saved,
) async {
  final storage = _SavedSession();
  final container = ProviderContainer(
    overrides: [
      secureStorageServiceProvider.overrideWithValue(storage),
      authRepositoryProvider.overrideWithValue(_Repo(error, saved)),
    ],
  );
  addTearDown(container.dispose);
  container.read(authProvider);
  for (
    var i = 0;
    i < 100 && container.read(authProvider).status == AuthStatus.unknown;
    i++
  ) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return (container.read(authProvider), storage);
}

void main() {
  test(
    'no connection at startup keeps the session with the saved account',
    () async {
      final (state, storage) = await _start(const NetworkException(), _user);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user?.fullName, 'Saved User');
      expect(storage.cleared, isFalse);
    },
  );

  test(
    'no connection and nothing saved goes to login but keeps the tokens',
    () async {
      final (state, storage) = await _start(const TimeoutAppException(), null);
      expect(state.status, AuthStatus.unauthenticated);
      expect(storage.cleared, isFalse);
    },
  );

  test('a server error (5xx) is treated like no connection', () async {
    final (state, storage) = await _start(
      const ServerException('down', statusCode: 503),
      _user,
    );
    expect(state.status, AuthStatus.authenticated);
    expect(storage.cleared, isFalse);
  });

  test('the server ending the session still logs out', () async {
    final (state, storage) = await _start(const UnauthorizedException(), _user);
    expect(state.status, AuthStatus.unauthenticated);
    expect(storage.cleared, isTrue);
  });

  test('unreadable phone storage at startup goes to login, not an endless splash', () async {
    final container = ProviderContainer(
      overrides: [secureStorageServiceProvider.overrideWithValue(_BrokenStorage())],
    );
    addTearDown(container.dispose);
    container.read(authProvider);
    for (var i = 0; i < 100 && container.read(authProvider).status == AuthStatus.unknown; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(container.read(authProvider).status, AuthStatus.unauthenticated);
  });
}
