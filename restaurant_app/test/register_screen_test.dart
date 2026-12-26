import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/auth/presentation/providers/auth_provider.dart';
import 'package:garuda_partner/features/auth/presentation/providers/phone_auth_provider.dart';
import 'package:garuda_partner/features/auth/presentation/screens/register_screen.dart';

/// Records what Register asks to send instead of calling Firebase.
class _RecordingPhoneAuth extends PhoneAuthNotifier {
  static final List<Map<String, String?>> sent = [];

  @override
  Future<bool> sendCode({
    required String phoneNumber,
    String? fullName,
    String? gender,
    String? email,
    String? password,
    String? emailCode,
  }) async {
    sent.add({'phone': phoneNumber, 'name': fullName, 'gender': gender, 'email': email, 'code': emailCode});
    return false;
  }
}

/// Accepts any email code, without a server.
class _FakeAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();

  @override
  Future<void> requestEmailCode(String email) async {}

  @override
  Future<void> verifyEmailCode({required String email, required String code}) async {}
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        phoneAuthProvider.overrideWith(_RecordingPhoneAuth.new),
        authProvider.overrideWith(_FakeAuth.new),
      ],
      child: const MaterialApp(home: RegisterScreen()),
    ),
  );
}

void main() {
  setUp(_RecordingPhoneAuth.sent.clear);

  testWidgets('gender is required before an OTP is sent', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Priya S');
    await tester.enterText(find.byType(TextFormField).at(1), '9840012345');
    await tester.ensureVisible(find.text('Get OTP'));
    await tester.tap(find.text('Get OTP'));
    await tester.pump();

    expect(find.text('Please choose your gender'), findsOneWidget);
    expect(_RecordingPhoneAuth.sent, isEmpty);
  });

  testWidgets('sends the +91 number, name and chosen gender once the terms are accepted', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Priya S');
    await tester.enterText(find.byType(TextFormField).at(1), '9840012345');
    await tester.enterText(find.byType(TextFormField).at(2), 'priya@example.com');
    await tester.enterText(find.byType(TextFormField).at(3), 'longpassword');
    await tester.ensureVisible(find.text('Female'));
    await tester.tap(find.text('Female'));
    await tester.ensureVisible(find.text('Get OTP'));
    await tester.tap(find.text('Get OTP'));
    await tester.pumpAndSettle();

    // Get OTP opens the terms first; nothing is sent until they're accepted.
    expect(_RecordingPhoneAuth.sent, isEmpty);
    await tester.scrollUntilVisible(find.text('Accept & Continue'), 600);
    await tester.pumpAndSettle();
    final boxes = find.byType(Checkbox);
    for (var i = 0; i < boxes.evaluate().length; i++) {
      await tester.tap(boxes.at(i));
      await tester.pump();
    }
    await tester.tap(find.text('Accept & Continue'));
    await tester.pumpAndSettle();

    // The email code comes before the phone OTP.
    expect(_RecordingPhoneAuth.sent, isEmpty);
    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();

    expect(_RecordingPhoneAuth.sent.single, {
      'phone': '+919840012345',
      'name': 'Priya S',
      'gender': 'female',
      'email': 'priya@example.com',
      'code': '123456',
    });
  });
}
