import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/auth/presentation/screens/login_screen.dart';

/// The phone login must lay out without overflowing on small phones, tall phones and wide
/// screens, and an empty submit must show the validator instead of calling Firebase.
void main() {
  for (final size in const [Size(360, 640), Size(402, 874), Size(1280, 800)]) {
    testWidgets('login lays out at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: LoginScreen())));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Login with Mobile'), findsOneWidget);
      expect(find.text('Register Here'), findsOneWidget);

      await tester.ensureVisible(find.text('Login with Mobile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Login with Mobile'));
      await tester.pump();
      expect(find.text('Mobile number is required'), findsOneWidget);
    });
  }

  testWidgets('the Email tab shows email + password and validates before calling #4', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: LoginScreen())));
    await tester.pump();

    await tester.ensureVisible(find.text('Email'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Email'));
    await tester.pumpAndSettle();
    expect(find.text('Login with Email'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);

    await tester.ensureVisible(find.text('Login with Email'));
    await tester.tap(find.text('Login with Email'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Email is required'), findsOneWidget);
  });
}
