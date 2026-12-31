import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/features/restaurants/presentation/widgets/menu_cart_bar.dart';

void main() {
  testWidgets('sits above the phone navigation buttons and opens the cart', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          // A phone with on-screen navigation buttons, 48 px tall.
          data: const MediaQueryData(
            size: Size(412, 915),
            padding: EdgeInsets.only(bottom: 48),
            viewPadding: EdgeInsets.only(bottom: 48),
          ),
          child: Scaffold(
            body: const SizedBox.expand(),
            bottomNavigationBar: MenuCartBar(
              itemCount: 5,
              subtotal: 523.95,
              onViewCart: () => opened++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('5 Items added'), findsOneWidget);
    expect(find.text('View Cart'), findsOneWidget);
    // The bar ends above the 48 px navigation area, not under it.
    final bar = tester.getRect(find.byType(Material).last);
    expect(bar.bottom, lessThanOrEqualTo(915 - 48));

    await tester.tap(find.text('View Cart'));
    expect(opened, 1);
  });

  testWidgets(
    'only the View Cart button opens the cart; hidden while scrolling',
    (tester) async {
      var opened = 0;
      Widget bar({required bool hidden}) => MaterialApp(
        home: Scaffold(
          bottomNavigationBar: MenuCartBar(
            itemCount: 2,
            subtotal: 120,
            hidden: hidden,
            onViewCart: () => opened++,
          ),
        ),
      );

      await tester.pumpWidget(bar(hidden: false));
      await tester.tap(find.text('2 Items added')); // the count, not the button
      expect(opened, 0);

      await tester.pumpWidget(bar(hidden: true));
      await tester.pumpAndSettle();
      expect(find.text('View Cart'), findsNothing);

      await tester.pumpWidget(bar(hidden: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View Cart'));
      expect(opened, 1);
    },
  );

  testWidgets('one item reads singular', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: MenuCartBar(
            itemCount: 1,
            subtotal: 52.5,
            onViewCart: () {},
          ),
        ),
      ),
    );
    expect(find.text('1 Item added'), findsOneWidget);
  });
}
