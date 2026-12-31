import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/admin_order_model.dart';
import '../../data/models/order_bill_model.dart';

/// Read-only order detail for admins: items, people, the customer's bill and, when the order
/// was priced with GST + slab billing, where the money goes (commission, payout, rider pay).
class OrderDetailDialog extends StatelessWidget {
  final AdminOrderModel order;

  const OrderDetailDialog({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final bill = order.bill;
    return AlertDialog(
      title: Text('Order ${order.orderNumber}'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${order.restaurantName} · ${order.status.label} · ${Formatters.dateTime(order.createdAt)}',
                style: AppTextStyles.bodySmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Customer: ${order.customerName} ${order.customerPhone}',
                style: AppTextStyles.bodySmall,
              ),
              if (order.deliveryAddressText.isNotEmpty)
                Text(
                  'Deliver to: ${order.deliveryAddressText}',
                  style: AppTextStyles.bodySmall,
                ),
              if (order.deliveryPartnerName != null)
                Text(
                  'Rider: ${order.deliveryPartnerName} ${order.deliveryPartnerPhone ?? ''}',
                  style: AppTextStyles.bodySmall,
                ),
              Text(
                'Payment: ${order.paymentMethod.toUpperCase()} · ${order.paymentStatus}',
                style: AppTextStyles.bodySmall,
              ),
              const _SectionTitle('Items'),
              for (final item in order.items)
                _Line(
                  '${item.quantity} × ${item.foodName}'
                  '${item.variantName != null ? ' (${item.variantName})' : ''}'
                  '${item.addonNames.isNotEmpty ? ' + ${item.addonNames.join(', ')}' : ''}',
                  item.lineTotal,
                ),
              const _SectionTitle('Bill'),
              if (bill != null) ..._billLines(bill) else ..._legacyLines(),
              if (order.hasSettlement) ...[
                const _SectionTitle('Settlement'),
                if (order.commissionAmount != null)
                  _Line('Garuda commission', order.commissionAmount!),
                if (order.commissionGst != null)
                  _Line('GST on commission', order.commissionGst!),
                if (order.restaurantPayout != null)
                  _Line(
                    'Restaurant payout',
                    order.restaurantPayout!,
                    bold: true,
                  ),
                if (order.riderPay != null)
                  _Line('Rider pay', order.riderPay!, bold: true),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  List<Widget> _billLines(OrderBillModel bill) => [
    _Line('Item total', bill.itemTotal),
    if (bill.packingCharge > 0) _Line('Packing charges', bill.packingCharge),
    if (bill.restaurantDiscount > 0)
      _Line('Restaurant offer', -bill.restaurantDiscount),
    _Line(
      'Delivery fee (incl. GST'
      '${bill.distanceKm != null ? ', ${Formatters.distanceKm(bill.distanceKm!)}' : ''})',
      bill.deliveryFeeTotal,
    ),
    if (bill.platformFee > 0)
      _Line('Platform fee (incl. GST)', bill.platformFee),
    if (bill.smallOrderFee > 0)
      _Line('Small order fee (incl. GST)', bill.smallOrderFee),
    _Line('Food GST (${_pct(bill.foodGstPercent)})', bill.foodGst),
    _Line(
      'CGST ${Formatters.currency(bill.foodCgst)} + SGST ${Formatters.currency(bill.foodSgst)}',
      null,
      muted: true,
    ),
    _Line(
      // Label only: this GST is already inside the delivery fee above, so it isn't a second charge.
      'Delivery fee includes ${Formatters.currency(bill.deliveryGst)} GST '
      '(${_pct(bill.serviceGstPercent)})',
      null,
      muted: true,
    ),
    if (bill.feesGst > 0)
      _Line(
        'Platform / small order fees include ${Formatters.currency(bill.feesGst)} GST',
        null,
        muted: true,
      ),
    if (bill.platformDiscount > 0)
      _Line(
        'Garuda coupon${bill.couponCode != null ? ' (${bill.couponCode})' : ''}',
        -bill.platformDiscount,
      ),
    if (bill.roundOff != 0) _Line('Round off', bill.roundOff),
    _Line('Paid by customer', bill.payable, bold: true),
  ];

  /// Orders from before the new billing only have the summary columns.
  List<Widget> _legacyLines() => [
    _Line('Subtotal', order.subtotal),
    if (order.packingCharge > 0) _Line('Packing charges', order.packingCharge),
    _Line('Delivery fee', order.deliveryFee),
    _Line('Tax', order.taxAmount),
    if (order.discountAmount > 0) _Line('Discount', -order.discountAmount),
    if (order.roundOff != 0) _Line('Round off', order.roundOff),
    _Line('Total', order.totalAmount, bold: true),
  ];

  static String _pct(double v) =>
      '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString()}%';
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Text(text, style: AppTextStyles.titleMedium),
  );
}

/// One label/amount row. Negative amounts are shown as "− ₹x".
class _Line extends StatelessWidget {
  final String label;
  final double? amount;
  final bool bold;
  final bool muted;

  const _Line(this.label, this.amount, {this.bold = false, this.muted = false});

  @override
  Widget build(BuildContext context) {
    var style = muted
        ? AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)
        : AppTextStyles.bodyMedium;
    if (bold) style = style.copyWith(fontWeight: FontWeight.w700);
    final value = amount;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          if (value != null)
            Text(
              value < 0
                  ? '− ${Formatters.currency(-value)}'
                  : Formatters.currency(value),
              style: style,
            ),
        ],
      ),
    );
  }
}
