import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/order_model.dart';
import '../providers/my_deliveries_provider.dart';
import 'pilot_card_decoration.dart';

/// The pickup handover at the restaurant, like Swiggy / Zomato (migration 0015): first
/// "Arrived at restaurant" (#124, the restaurant's app then shows "<name> has arrived"),
/// then the 4-digit code the restaurant reads out from its app (#125), which proves the
/// food was handed over and starts the delivery.
class PickupActions extends ConsumerStatefulWidget {
  final OrderModel order;

  const PickupActions({super.key, required this.order});

  @override
  ConsumerState<PickupActions> createState() => _PickupActionsState();
}

class _PickupActionsState extends ConsumerState<PickupActions> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() call) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await call();
    } catch (e) {
      if (!mounted) return;
      final failure = Failure.fromException(e);
      // A wrong code shows under the box; anything else (e.g. cancelled) as a SnackBar.
      final raw = failure.fieldErrors['code'];
      final codeError = raw is List && raw.isNotEmpty
          ? raw.first.toString()
          : null;
      if (codeError != null) {
        setState(() => _error = codeError);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(myDeliveriesProvider.notifier);
    if (widget.order.riderArrivedAt == null) {
      return AppButton(
        label: 'Arrived at restaurant',
        icon: Icons.storefront_rounded,
        isLoading: _busy,
        onPressed: _busy
            ? null
            : () => _run(() => notifier.markArrived(widget.order.id)),
      );
    }
    final ready = _code.text.length == 4;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: pilotCardDecoration(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Pickup code', style: AppTextStyles.titleMedium),
          const SizedBox(height: 2),
          Text(
            'Ask ${widget.order.restaurantName} for the 4-digit code shown in their app.',
            style: AppTextStyles.caption,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _code,
            enabled: !_busy,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: AppTextStyles.headlineLarge.copyWith(letterSpacing: 16),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••',
              errorText: _error,
              filled: true,
              fillColor: AppColors.chipBackground,
            ),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => ready && !_busy ? _confirm(notifier) : null,
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Confirm pickup',
            icon: Icons.inventory_2_rounded,
            isLoading: _busy,
            onPressed: ready && !_busy ? () => _confirm(notifier) : null,
          ),
        ],
      ),
    );
  }

  void _confirm(MyDeliveriesNotifier notifier) =>
      _run(() => notifier.pickUp(widget.order.id, _code.text));
}
