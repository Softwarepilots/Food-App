import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/core/providers/core_providers.dart';
import 'package:foodapp_customer/core/storage/secure_storage_service.dart';
import 'package:foodapp_customer/features/auth/domain/repositories/auth_repository.dart';
import 'package:foodapp_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:foodapp_customer/features/cart/data/models/cart_item_model.dart';
import 'package:foodapp_customer/features/cart/presentation/providers/cart_provider.dart';
import 'package:foodapp_customer/features/menu/data/models/food_model.dart';

/// No saved session, so build() settles on unauthenticated without the platform plugin.
class _NoTokenStorage extends SecureStorageService {
  @override
  Future<String?> get accessToken async => null;
}

/// The logout server call always fails (offline).
class _OfflineRepository implements AuthRepository {
  @override
  Future<void> logout() async => throw const NetworkException();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'logout ends logged out and resets user state even when the server call fails',
    () async {
      final container = ProviderContainer(
        overrides: [
          secureStorageServiceProvider.overrideWithValue(_NoTokenStorage()),
          authRepositoryProvider.overrideWithValue(_OfflineRepository()),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(cartProvider.notifier)
          .addItem(
            CartItemModel(
              restaurantId: 'r-1',
              restaurantName: 'Spice Garden',
              food: FoodModel.fromJson({
                'id': 'f-1',
                'name': 'Masala Dosa',
                'base_price': '120.00',
              }),
              quantity: 1,
            ),
          );
      expect(container.read(cartProvider).items, isNotEmpty);

      await container.read(authProvider.notifier).logout(); // must not throw

      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
      expect(
        container.read(cartProvider).items,
        isEmpty,
      ); // the next user starts with an empty cart
    },
  );
}
