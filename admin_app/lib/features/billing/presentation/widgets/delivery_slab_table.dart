import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The text controllers for one editable slab row; the screen owns and disposes them.
class SlabControllers {
  SlabControllers({String km = '', String fee = '', String riderPay = ''})
    : km = TextEditingController(text: km),
      fee = TextEditingController(text: fee),
      riderPay = TextEditingController(text: riderPay);

  final TextEditingController km;
  final TextEditingController fee;

  /// Blank = the base pay + per-km formula pays the Pilot for this slab.
  final TextEditingController riderPay;

  void dispose() {
    km.dispose();
    fee.dispose();
    riderPay.dispose();
  }
}

/// "Up to X km → ₹ customer fee, ₹ Pilot pay" rows, nearest first, with add/remove. A null
/// [onAdd]/[onRemove] hides that action (20-row cap, 1-row minimum).
class DeliverySlabTable extends StatelessWidget {
  final List<SlabControllers> rows;
  final bool enabled;
  final VoidCallback? onAdd;
  final ValueChanged<int>? onRemove;

  const DeliverySlabTable({
    super.key,
    required this.rows,
    required this.enabled,
    this.onAdd,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${i + 1}.',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Text('Up to', style: AppTextStyles.bodyMedium),
                const SizedBox(width: 12),
                SizedBox(
                  width: 140,
                  child: TextField(
                    key: ValueKey('slab-km-$i'),
                    controller: rows[i].km,
                    enabled: enabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Distance',
                      suffixText: 'km',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                const Icon(
                  Icons.arrow_forward,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 160,
                  child: TextField(
                    key: ValueKey('slab-fee-$i'),
                    controller: rows[i].fee,
                    enabled: enabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Customer fee incl. GST',
                      prefixText: '₹ ',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 160,
                  child: TextField(
                    key: ValueKey('slab-pay-$i'),
                    controller: rows[i].riderPay,
                    enabled: enabled,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Pilot pay',
                      hintText: 'Formula',
                      prefixText: '₹ ',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Remove slab',
                  icon: const Icon(Icons.delete_outline),
                  color: AppColors.error,
                  onPressed: enabled && onRemove != null
                      ? () => onRemove!(i)
                      : null,
                ),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: enabled ? onAdd : null,
          icon: const Icon(Icons.add),
          label: const Text('Add slab'),
        ),
      ],
    );
  }
}
