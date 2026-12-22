import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/auth/presentation/screens/login_screen.dart';

/// The login card must fill the screen without overflowing on small phones, tall phones
/// and the wide (side-by-side) layout.
void main() {
  for (final size in const [Size(360, 640), Size(402, 874), Size(1280, 800)]) {
    testWidgets(
      'login lays out at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: LoginScreen())),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Forgot password?'), findsOneWidget);
        expect(find.text('RESTAURANT PARTNER'), findsOneWidget);

        // Empty submit shows the field validators instead of calling the API.
        await tester.ensureVisible(find.text('Log in'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Log in'));
        await tester.pump();
        expect(find.text('Email is required'), findsOneWidget);
        expect(find.text('Password is required'), findsOneWidget);
      },
    );
  }
}
