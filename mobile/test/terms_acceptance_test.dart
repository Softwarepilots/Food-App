import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/theme/app_theme.dart';
import 'package:foodapp_customer/features/profile/data/legal_documents.dart';
import 'package:foodapp_customer/features/profile/presentation/screens/legal_page_screen.dart';
import 'package:go_router/go_router.dart';

/// Phone Entry sends the first OTP only after the Terms' agreement card is fully ticked.
void main() {
  test('every policy in the package has a unique id', () {
    expect(customerPolicies, hasLength(10));
    expect(customerPolicies.map((d) => d.id).toSet(), hasLength(10));
    expect(customerPolicyById('refund'), customerRefund);
  });

  testWidgets(
    'Accept & Continue stays off until both boxes are ticked, then pops true',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      bool? result;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => TextButton(
              onPressed: () async =>
                  result = await context.push<bool>('/accept'),
              child: const Text('open'),
            ),
          ),
          GoRoute(
            path: '/accept',
            builder: (_, _) => const LegalPageScreen(
              document: customerTerms,
              askToAccept: true,
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Accept & Continue'), 600);
      await tester.pumpAndSettle();
      final boxes = find.byType(Checkbox);
      expect(boxes, findsNWidgets(2));

      await tester.tap(boxes.at(0));
      await tester.pump();
      await tester.tap(find.text('Accept & Continue'));
      await tester.pumpAndSettle();
      expect(result, isNull, reason: 'Privacy Policy box still unticked');

      await tester.tap(boxes.at(1));
      await tester.pump();
      await tester.tap(find.text('Accept & Continue'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    },
  );
}
