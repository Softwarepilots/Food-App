import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/theme/app_theme.dart';
import 'package:garuda_delivery/features/settings/presentation/screens/legal_page_screen.dart';

/// Register sends the OTP only after the terms' agreement card is fully ticked.
void main() {
  testWidgets(
    'Accept & Continue stays off until every box is ticked, then pops true',
    (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => const LegalPageScreen.acceptTerms(),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Accept & Continue'), 600);
      await tester.pumpAndSettle();
      expect(find.text('Terms & Conditions Agreement'), findsOneWidget);

      final boxes = find.byType(Checkbox);
      expect(boxes, findsNWidgets(3));
      await tester.tap(find.text('Accept & Continue'));
      await tester.pumpAndSettle();
      expect(result, isNull, reason: 'button is disabled with nothing ticked');

      for (var i = 0; i < 3; i++) {
        await tester.tap(boxes.at(i));
        await tester.pump();
      }
      await tester.tap(find.text('Accept & Continue'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    },
  );
}
