import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/features/auth/presentation/screens/phone_entry_screen.dart';
import 'package:foodapp_customer/features/auth/presentation/screens/welcome_screen.dart';

/// Welcome and Login must lay out without overflow on a small phone, a tall phone and a
/// wide (web) screen; Login has no social sign-in and validates before calling Firebase.
void main() {
  for (final size in const [Size(360, 640), Size(402, 874), Size(1280, 800)]) {
    final label = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('Welcome lays out at $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Get Started'), findsOneWidget);
    });

    testWidgets('Login lays out at $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PhoneEntryScreen())));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Welcome to Garuda!'), findsOneWidget);
      expect(find.text('Continue with Mobile Number'), findsOneWidget);
      expect(find.textContaining('Google'), findsNothing);

      await tester.ensureVisible(find.text('Continue with Mobile Number'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue with Mobile Number'));
      await tester.pump();
      expect(find.text('Mobile number is required'), findsOneWidget);
    });
  }
}
