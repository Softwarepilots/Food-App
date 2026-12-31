import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/bill_model.dart';

/// The server's bill line by line: Checkout's #107 quote ("To pay") and a placed
/// order's frozen `bill` on Order Detail ("Total paid"). Display only.
///
/// The delivery, platform and small-order fees are shown GST-inclusive, so the GST
/// line is the food GST alone and the fees' own GST is a note under the split; that
/// way the lines add up to the total.
class BillDetailsCard extends StatefulWidget {
  const BillDetailsCard({
    super.key,
    required this.bill,
    this.totalLabel = 'To pay',
  });

  final BillModel bill;
  final String totalLabel;

  @override
  State<BillDetailsCard> createState() => _BillDetailsCardState();
}

class _BillDetailsCardState extends State<BillDetailsCard> {
  bool _showGstSplit = false;

  static String _percent(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final bill = widget.bill;
    final halfFood = _percent(bill.foodGstPercent / 2);
    final halfService = _percent(bill.serviceGstPercent / 2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BillLine(label: 'Item total', amount: bill.itemTotal),
        if (bill.packingCharge > 0)
          BillLine(label: 'Packing charges', amount: bill.packingCharge),
        if (bill.restaurantDiscount > 0)
          BillLine(
            label: 'Restaurant offer',
            amount: bill.restaurantDiscount,
            isDiscount: true,
          ),
        BillLine(
          label: 'Delivery fee',
          caption: '${Formatters.distanceKm(bill.distanceKm)} · incl. GST',
          amount: bill.deliveryFeeTotal,
        ),
        if (bill.platformFee > 0)
          BillLine(
            label: 'Platform fee',
            caption: 'incl. GST',
            amount: bill.platformFee,
          ),
        if (bill.smallOrderFee > 0)
          BillLine(
            label: 'Small order fee',
            caption:
                'Orders below ${Formatters.currency(bill.smallOrderBelow)} · incl. GST',
            amount: bill.smallOrderFee,
          ),
        InkWell(
          onTap: () => setState(() => _showGstSplit = !_showGstSplit),
          child: BillLine(
            label: 'GST',
            trailingIcon: _showGstSplit
                ? Icons.keyboard_arrow_up
                : Icons.keyboard_arrow_down,
            amount: bill.foodGst,
          ),
        ),
        if (_showGstSplit) ...[
          BillLine(
            label: 'CGST on food ($halfFood%)',
            amount: bill.foodCgst,
            isDetail: true,
          ),
          BillLine(
            label: 'SGST on food ($halfFood%)',
            amount: bill.foodSgst,
            isDetail: true,
          ),
          if (bill.deliveryGst > 0)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2, bottom: 4),
              child: Text(
                'Delivery fee includes ${Formatters.currency(bill.deliveryGst)} GST '
                '(CGST $halfService% ${Formatters.currency(bill.deliveryCgst)} + '
                'SGST $halfService% ${Formatters.currency(bill.deliverySgst)}).',
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          if (bill.feesGst > 0)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2, bottom: 4),
              child: Text(
                'Platform and small order fees include '
                '${Formatters.currency(bill.feesGst)} GST ($halfService% + $halfService%).',
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
        if (bill.platformDiscount > 0)
          BillLine(
            label: bill.couponCode != null
                ? 'Garuda coupon (${bill.couponCode})'
                : 'Garuda coupon',
            amount: bill.platformDiscount,
            isDiscount: true,
          ),
        if (bill.roundOff != 0)
          BillLine(
            label: 'Round off',
            amount: bill.roundOff.abs(),
            sign: bill.roundOff > 0 ? '+ ' : '- ',
          ),
        const Divider(color: AppColors.divider),
        BillLine(label: widget.totalLabel, amount: bill.payable, isTotal: true),
      ],
    );
  }
}

/// One label / amount row of a bill.
class BillLine extends StatelessWidget {
  const BillLine({
    super.key,
    required this.label,
    required this.amount,
    this.caption,
    this.isDiscount = false,
    this.isTotal = false,
    this.isDetail = false,
    this.sign,
    this.trailingIcon,
  });

  final String label;
  final double amount;
  final String? caption;

  /// Shown as "- ₹x" in green.
  final bool isDiscount;
  final bool isTotal;

  /// An indented, secondary line (the CGST/SGST split).
  final bool isDetail;

  /// Overrides the "- " prefix, e.g. "+ " for a positive round off.
  final String? sign;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    var style = isTotal ? AppTextStyles.titleMedium : AppTextStyles.bodyMedium;
    if (isDetail) {
      style = AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary);
    } else if (isDiscount) {
      style = style.copyWith(color: AppColors.success);
    }
    final prefix = sign ?? (isDiscount ? '- ' : '');

    return Padding(
      padding: EdgeInsets.only(left: isDetail ? 12 : 0, top: 4, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(label, style: style)),
                    if (trailingIcon != null)
                      Icon(
                        trailingIcon,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                  ],
                ),
                if (caption != null)
                  Text(
                    caption!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text('$prefix${Formatters.currency(amount)}', style: style),
        ],
      ),
    );
  }
}
