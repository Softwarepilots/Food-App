import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/theme/app_theme.dart';
import 'package:garuda_delivery/features/orders/data/models/order_model.dart';
import 'package:garuda_delivery/features/orders/presentation/widgets/order_details_widgets.dart';

/// The theme gives outlined buttons a full-width minimum size; the Copy button sits in a
/// Row next to the address, so without its own size it squeezed the address into a
/// one-letter-wide column on real phones.
void main() {
  testWidgets('customer address keeps its width next to the Copy button', (
    tester,
  ) async {
    final order = OrderModel.fromJson({
      'id': 'o1',
      'order_number': 'GD1',
      'status': 'out_for_delivery',
      'customer_name': 'aravind',
      'delivery_address_text': '20, Nehru Nagar, Karaikal',
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CustomerAddressCard(
            order: order,
            onCopy: () {},
            onCall: () {},
            onChat: () {},
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final address = tester.getSize(find.text('20, Nehru Nagar, Karaikal'));
    expect(address.width, greaterThan(100));
    final copy = tester.getSize(find.widgetWithText(OutlinedButton, 'Copy'));
    expect(copy.width, lessThan(150));
  });

  testWidgets('before pickup the drop address stays hidden', (tester) async {
    final order = OrderModel.fromJson({
      'id': 'o1',
      'order_number': 'GD1',
      'status': 'ready_for_pickup',
      'customer_name': 'aravind',
      'delivery_address_text': '20, Nehru Nagar, Karaikal',
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CustomerAddressCard(
            order: order,
            onCopy: () {},
            onCall: () {},
            onChat: () {},
          ),
        ),
      ),
    );

    expect(find.text('20, Nehru Nagar, Karaikal'), findsNothing);
    expect(find.text('Shown after you pick up the order'), findsOneWidget);
    expect(find.text('Copy'), findsNothing);
    expect(find.text('aravind'), findsOneWidget);
  });
}
