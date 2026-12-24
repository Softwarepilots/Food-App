import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/auth/data/models/user_model.dart';
import 'package:garuda_partner/features/auth/presentation/providers/auth_provider.dart';
import 'package:garuda_partner/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';
import 'package:garuda_partner/features/restaurant/presentation/providers/restaurant_provider.dart';
import 'package:garuda_partner/features/restaurant/presentation/screens/restaurant_profile_screen.dart';

const _user = UserModel(
  id: '3f9a1c2b-0000-4000-8000-000000000001',
  phoneNumber: '+919840012345',
  fullName: 'Murugan S',
  role: 'restaurant_owner',
);

const _restaurant = RestaurantModel(
  id: 'r-1',
  name: 'Hotel Sri Murugan',
  coverImageUrl: '',
  addressLine: 'No.12 Gandhi Nagar',
  city: 'Karaikal',
  averageRating: 4.5,
  totalReviews: 120,
  isActive: true,
  isAcceptingOrders: true,
  approvalStatus: 'approved',
  displayStatus: 'open',
);

/// Signed in without touching storage or the API.
class _SignedIn extends AuthNotifier {
  @override
  AuthState build() => const AuthState.authenticated(_user);
}

class _MyRestaurant extends MyRestaurantNotifier {
  @override
  Future<RestaurantModel?> build() async => _restaurant;
}

/// No polling timer in tests.
class _Unread extends UnreadCountNotifier {
  @override
  int build() => 3;
}

void main() {
  testWidgets('Profile shows the restaurant, owner, partner ID and menu rows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_SignedIn.new),
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          unreadNotificationsCountProvider.overrideWith(_Unread.new),
        ],
        child: const MaterialApp(home: RestaurantProfileScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('Hotel Sri Murugan'), findsOneWidget);
    expect(find.text('Owner: Murugan S'), findsOneWidget);
    expect(find.text('Restaurant Partner ID: RP-3F9A1C'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('4.5 (120)'), findsOneWidget);
    for (final row in [
      'Restaurant Details',
      'Operating Hours',
      'Restaurant Location',
      'GST / Documents',
      'Earnings',
      'Wallet & Payouts',
      'Notifications',
      'Settings',
      'Contact Support',
      'Logout',
    ]) {
      expect(find.text(row), findsOneWidget, reason: row);
    }
    expect(find.byKey(const Key('profile-unread-badge')), findsOneWidget);
  });

  testWidgets('Logout asks for confirmation first', (tester) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_SignedIn.new),
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          unreadNotificationsCountProvider.overrideWith(_Unread.new),
        ],
        child: const MaterialApp(home: RestaurantProfileScreen()),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Logout'));
    await tester.pumpAndSettle();

    expect(find.text('Log out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Log out?'), findsNothing);
  });
}
