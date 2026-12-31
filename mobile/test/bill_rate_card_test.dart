import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/utils/formatters.dart';
import 'package:foodapp_customer/features/orders/data/models/bill_model.dart';
import 'package:foodapp_customer/features/orders/presentation/widgets/bill_details_card.dart';

/// A ₹100 order 1.5 km away on the Karaikal rate card (migration 0018): ₹20 delivery,
/// ₹5 platform fee, ₹10 small-order fee (below ₹149), all GST included.
const _json = {
  'distance_km': '1.5',
  'item_total': '100.00',
  'packing_charge': '0.00',
  'restaurant_discount': '0.00',
  'food_taxable': '100.00',
  'food_gst': '5.00',
  'food_cgst': '2.50',
  'food_sgst': '2.50',
  'food_gst_percent': '5.00',
  'delivery_fee_total': '20.00',
  'delivery_fee': '16.95',
  'delivery_gst': '3.05',
  'delivery_cgst': '1.52',
  'delivery_sgst': '1.53',
  'service_gst_percent': '18.00',
  'platform_fee': '5.00',
  'small_order_fee': '10.00',
  'small_order_below': '149.00',
  'fees_gst': '2.29',
  'platform_discount': '0.00',
  'coupon_code': null,
  'total': '140.00',
  'round_off': '0.00',
  'payable': '140.00',
};

void main() {
  test('reads the 0018 fees, and an older bill without them as 0', () {
    final bill = BillModel.fromJson(_json);
    expect(
      [
        bill.platformFee,
        bill.smallOrderFee,
        bill.smallOrderBelow,
        bill.feesGst,
      ],
      [5, 10, 149, 2.29],
    );
    const added = [
      'platform_fee',
      'small_order_fee',
      'small_order_below',
      'fees_gst',
    ];
    final old = BillModel.fromJson(
      Map.of(_json)..removeWhere((k, _) => added.contains(k)),
    );
    expect([old.platformFee, old.smallOrderFee], [0, 0]);
  });

  testWidgets('shows the platform and small order fee lines', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BillDetailsCard(bill: BillModel.fromJson(_json)),
          ),
        ),
      ),
    );

    expect(find.text('Platform fee'), findsOneWidget);
    expect(find.text('Small order fee'), findsOneWidget);
    expect(
      find.text('Orders below ${Formatters.currency(149)} · incl. GST'),
      findsOneWidget,
    );
    expect(find.text(Formatters.currency(140)), findsOneWidget);
  });

  testWidgets('hides both lines when the fees are 0', (tester) async {
    final json = {
      ..._json,
      'platform_fee': '0.00',
      'small_order_fee': '0.00',
      'fees_gst': '0.00',
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BillDetailsCard(bill: BillModel.fromJson(json))),
      ),
    );
    expect(find.text('Platform fee'), findsNothing);
    expect(find.text('Small order fee'), findsNothing);
  });
}
