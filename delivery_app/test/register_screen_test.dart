import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/features/auth/presentation/providers/auth_provider.dart';
import 'package:garuda_delivery/features/auth/presentation/screens/register_screen.dart';

/// Skips the session restore and answers #3 like the server does for a taken email.
class _EmailTakenAuth extends AuthNotifier {
  static final List<String> sentEmails = [];

  @override
  AuthState build() => const AuthState.unauthenticated();

  @override
  Future<void> register({
    required String email,
    required String phoneNumber,
    required String fullName,
    required String password,
  }) async {
    sentEmails.add(email);
    if (email != 'taken@x.in') return;
    throw const ValidationException(
      'Please check the highlighted fields.',
      fieldErrors: {
        'email': ['Already in use.'],
      },
    );
  }
}

void main() {
  testWidgets('a server field error shows under its field', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(_EmailTakenAuth.new)],
        child: const MaterialApp(home: RegisterScreen()),
      ),
    );

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Karthik Raja');
    await tester.enterText(fields.at(1), 'taken@x.in');
    await tester.enterText(fields.at(2), '+919840012345');
    await tester.enterText(fields.at(3), 'longpassword');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Already in use.'), findsOneWidget);

    // The old error must not block the retry with a corrected value.
    await tester.enterText(fields.at(1), 'free@x.in');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(_EmailTakenAuth.sentEmails, ['taken@x.in', 'free@x.in']);
    expect(find.text('Already in use.'), findsNothing);
  });

  testWidgets('a malformed phone number is caught before sending', (
    tester,
  ) async {
    _EmailTakenAuth.sentEmails.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(_EmailTakenAuth.new)],
        child: const MaterialApp(home: RegisterScreen()),
      ),
    );
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Karthik Raja');
    await tester.enterText(fields.at(1), 'free@x.in');
    await tester.enterText(fields.at(2), '0123');
    await tester.enterText(fields.at(3), 'longpassword');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Enter a valid phone number'), findsOneWidget);
    expect(_EmailTakenAuth.sentEmails, isEmpty);
  });
}
