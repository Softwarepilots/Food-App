import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/features/auth/presentation/screens/login_screen.dart';

/// The Pilot login must lay out without overflow on a small phone, a tall phone and a wide
/// screen, offer support and registration, and validate the number before calling Firebase.
void main() {
  for (final size in const [Size(360, 640), Size(402, 874), Size(1280, 800)]) {
    testWidgets('login lays out at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: LoginScreen())));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Welcome Back!'), findsOneWidget);
      expect(find.text('Login with Support'), findsOneWidget);
      expect(find.text('Register Here'), findsOneWidget);

      await tester.ensureVisible(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Mobile number is required'), findsOneWidget);
    });
  }
}
