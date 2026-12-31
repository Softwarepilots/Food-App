import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/admin_page_header.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/billing_settings_model.dart';
import '../providers/billing_settings_provider.dart';
import '../widgets/delivery_slab_table.dart';

/// "Billing & Rates": the minimum order, GST rates, platform and small-order fees, rider pay and
/// delivery fee slabs (customer fee + Pilot pay per slab) every new order is priced with (#108
/// load, #109 save). Orders keep the rates they were placed with.
class BillingSettingsScreen extends ConsumerStatefulWidget {
  const BillingSettingsScreen({super.key});

  @override
  ConsumerState<BillingSettingsScreen> createState() =>
      _BillingSettingsScreenState();
}

class _BillingSettingsScreenState extends ConsumerState<BillingSettingsScreen> {
  final _minimumOrder = TextEditingController();
  final _foodGst = TextEditingController();
  final _serviceGst = TextEditingController();
  final _riderBasePay = TextEditingController();
  final _riderBaseDistance = TextEditingController();
  final _riderPerKm = TextEditingController();
  final _riderCashLimit = TextEditingController();
  final _platformFee = TextEditingController();
  final _smallOrderFee = TextEditingController();
  final _smallOrderBelow = TextEditingController();
  final List<SlabControllers> _slabs = [];

  /// Errors found before sending; cleared on the next Save. Server errors come from the provider.
  Map<String, List<String>> _clientErrors = const {};

  /// Copied from the provider each build so the fields lock while #109 runs.
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<BillingSettingsModel?>(
      billingSettingsProvider.select((s) => s.settings),
      (previous, next) {
        if (next == null || next == previous) return;
        _fill(next);
        if (mounted) setState(() {});
      },
      fireImmediately: true,
    );
  }

  void _fill(BillingSettingsModel s) {
    _minimumOrder.text = _trim(s.minimumOrder);
    _foodGst.text = _trim(s.foodGstPercent);
    _serviceGst.text = _trim(s.serviceGstPercent);
    _riderBasePay.text = _trim(s.riderBasePay);
    _riderBaseDistance.text = _trim(s.riderBaseDistanceKm);
    _riderPerKm.text = _trim(s.riderPerKm);
    _riderCashLimit.text = _trim(s.riderCashLimit);
    _platformFee.text = _trim(s.platformFee);
    _smallOrderFee.text = _trim(s.smallOrderFee);
    _smallOrderBelow.text = _trim(s.smallOrderBelow);
    for (final row in _slabs) {
      row.dispose();
    }
    _slabs
      ..clear()
      ..addAll([
        for (final slab in s.slabs)
          SlabControllers(
            km: _trim(slab.maxDistanceKm),
            fee: _trim(slab.fee),
            riderPay: slab.riderPay == null ? '' : _trim(slab.riderPay!),
          ),
      ]);
    if (_slabs.isEmpty) _slabs.add(SlabControllers());
  }

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  static double? _parse(TextEditingController c) =>
      double.tryParse(c.text.trim());

  /// Blank = null (the formula pays); anything else that isn't a number = -1, so validation
  /// flags the row instead of silently dropping what was typed.
  static double? _parseOptional(TextEditingController c) =>
      c.text.trim().isEmpty ? null : (_parse(c) ?? -1);

  @override
  void dispose() {
    for (final c in [
      _minimumOrder,
      _foodGst,
      _serviceGst,
      _riderBasePay,
      _riderBaseDistance,
      _riderPerKm,
      _riderCashLimit,
      _platformFee,
      _smallOrderFee,
      _smallOrderBelow,
    ]) {
      c.dispose();
    }
    for (final row in _slabs) {
      row.dispose();
    }
    super.dispose();
  }

  void _addSlab() {
    if (_slabs.length >= BillingSettingsModel.maxSlabs) return;
    setState(() => _slabs.add(SlabControllers()));
  }

  void _removeSlab(int index) {
    if (_slabs.length <= 1) return;
    setState(() => _slabs.removeAt(index).dispose());
  }

  Future<void> _save() async {
    final slabValues = [
      for (final row in _slabs) (_parse(row.km), _parse(row.fee)),
    ];
    final riderPays = [for (final row in _slabs) _parseOptional(row.riderPay)];
    final errors = BillingSettingsModel.validate(
      minimumOrder: _parse(_minimumOrder),
      foodGstPercent: _parse(_foodGst),
      serviceGstPercent: _parse(_serviceGst),
      riderBasePay: _parse(_riderBasePay),
      riderBaseDistanceKm: _parse(_riderBaseDistance),
      riderPerKm: _parse(_riderPerKm),
      riderCashLimit: _parse(_riderCashLimit),
      platformFee: _parse(_platformFee),
      smallOrderFee: _parse(_smallOrderFee),
      smallOrderBelow: _parse(_smallOrderBelow),
      slabs: slabValues,
      riderPays: riderPays,
    );
    setState(() => _clientErrors = errors);
    if (errors.isNotEmpty) return;

    final saved = await ref
        .read(billingSettingsProvider.notifier)
        .save(
          BillingSettingsModel(
            minimumOrder: _parse(_minimumOrder)!,
            foodGstPercent: _parse(_foodGst)!,
            serviceGstPercent: _parse(_serviceGst)!,
            riderBasePay: _parse(_riderBasePay)!,
            riderBaseDistanceKm: _parse(_riderBaseDistance)!,
            riderPerKm: _parse(_riderPerKm)!,
            riderCashLimit: _parse(_riderCashLimit)!,
            platformFee: _parse(_platformFee)!,
            smallOrderFee: _parse(_smallOrderFee)!,
            smallOrderBelow: _parse(_smallOrderBelow)!,
            slabs: [
              for (var i = 0; i < slabValues.length; i++)
                DeliverySlabModel(
                  maxDistanceKm: slabValues[i].$1!,
                  fee: slabValues[i].$2!,
                  riderPay: riderPays[i],
                ),
            ],
          ),
        );
    if (saved && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Rates saved.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(billingSettingsProvider);

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AdminPageHeader(
              title: 'Billing & Rates',
              actions: [
                IconButton(
                  tooltip: 'Reload',
                  icon: const Icon(Icons.refresh),
                  onPressed: state.isSaving
                      ? null
                      : () => ref.read(billingSettingsProvider.notifier).load(),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadow,
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: _buildBody(state),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BillingSettingsState state) {
    if (state.settings == null && state.isLoading) {
      return const LoadingIndicator();
    }
    if (state.settings == null && state.failure != null) {
      return ErrorView(
        failure: state.failure!,
        onRetry: () => ref.read(billingSettingsProvider.notifier).load(),
      );
    }

    final errors = _clientErrors.isNotEmpty
        ? _clientErrors
        : _serverErrors(state);
    final slabErrors = [for (final key in _slabKeys) ...?errors[key]];
    final otherErrors = [
      for (final entry in errors.entries)
        if (!_formKeys.contains(entry.key) && !_slabKeys.contains(entry.key))
          ...entry.value,
    ];
    final updatedAt = state.settings?.updatedAt;
    _isSaving = state.isSaving;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Orders & GST', style: AppTextStyles.titleMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          children: [
            _field(
              _minimumOrder,
              'Minimum order',
              errors['minimum_order'],
              prefix: '₹ ',
            ),
            _field(
              _foodGst,
              'Food GST',
              errors['food_gst_percent'],
              suffix: '%',
            ),
            _field(
              _serviceGst,
              'Service GST (delivery, commission)',
              errors['service_gst_percent'],
              suffix: '%',
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text('Platform & small-order fees', style: AppTextStyles.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Both include service GST and show as their own lines on the customer\'s bill. '
          'The small-order fee applies when the food total is below the amount set; 0 turns a fee off.',
          style: AppTextStyles.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          children: [
            _field(
              _platformFee,
              'Platform fee',
              errors['platform_fee'],
              prefix: '₹ ',
            ),
            _field(
              _smallOrderFee,
              'Small-order fee',
              errors['small_order_fee'],
              prefix: '₹ ',
            ),
            _field(
              _smallOrderBelow,
              'For food totals below',
              errors['small_order_below'],
              prefix: '₹ ',
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text('Rider pay', style: AppTextStyles.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Used only for slabs with a blank Pilot pay: base pay covers trips up to the base distance; '
          'every km after that adds the per-km rate.',
          style: AppTextStyles.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          children: [
            _field(
              _riderBasePay,
              'Base pay',
              errors['rider_base_pay'],
              prefix: '₹ ',
            ),
            _field(
              _riderBaseDistance,
              'Base distance',
              errors['rider_base_distance_km'],
              suffix: 'km',
            ),
            _field(
              _riderPerKm,
              'Per km after that',
              errors['rider_per_km'],
              prefix: '₹ ',
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text('Rider cash limit', style: AppTextStyles.titleMedium),
        const SizedBox(height: 4),
        Text(
          'A rider holding this much cash from cash-on-delivery orders can\'t accept another cash order '
          'until they deposit it with Garuda. Online-paid orders are never blocked.',
          style: AppTextStyles.bodySmall,
        ),
        const SizedBox(height: 12),
        _field(
          _riderCashLimit,
          'Rider cash limit',
          errors['rider_cash_limit'],
          prefix: '₹ ',
        ),
        const SizedBox(height: 28),
        Text('Delivery fee slabs', style: AppTextStyles.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Customer fees include 18% GST. Pilot pay is what the Pilot earns for a trip in that slab '
          '(blank = the rider pay formula above). Customers beyond the last slab can\'t order.',
          style: AppTextStyles.bodySmall,
        ),
        const SizedBox(height: 12),
        DeliverySlabTable(
          rows: _slabs,
          enabled: !state.isSaving,
          onAdd: _slabs.length < BillingSettingsModel.maxSlabs
              ? _addSlab
              : null,
          onRemove: _slabs.length > 1 ? _removeSlab : null,
        ),
        for (final message in slabErrors) _errorLine(message),
        const SizedBox(height: 28),
        for (final message in otherErrors) _errorLine(message),
        if (state.saveFailure != null &&
            state.saveFailure!.fieldErrors.isEmpty &&
            _clientErrors.isEmpty)
          _errorLine(state.saveFailure!.message),
        const SizedBox(height: 8),
        Row(
          children: [
            // The theme's buttons have an infinite minimum width (full-width forms), which a Row
            // can't lay out, so the button gets a fixed width here.
            SizedBox(
              width: 240,
              child: AppButton(
                label: 'Save rates',
                icon: Icons.save_outlined,
                isLoading: state.isSaving,
                // The form may still hold the saved copy from the last visit: only save once
                // the current rates have loaded, so stale ones can never overwrite them.
                onPressed: state.isLoading ? null : _save,
              ),
            ),
            const SizedBox(width: 16),
            if (updatedAt != null)
              Flexible(
                child: Text(
                  'Last saved ${Formatters.dateTime(updatedAt)}. New rates apply to new orders only.',
                  style: AppTextStyles.bodySmall,
                ),
              ),
          ],
        ),
      ],
    );
  }

  static const _formKeys = {
    'minimum_order',
    'food_gst_percent',
    'service_gst_percent',
    'rider_base_pay',
    'rider_base_distance_km',
    'rider_per_km',
    'rider_cash_limit',
    'platform_fee',
    'small_order_fee',
    'small_order_below',
  };

  /// The server names slab problems `slabs`, or by the slab's own field (`max_distance_km`, `fee`).
  static const _slabKeys = {'slabs', 'max_distance_km', 'fee', 'rider_pay'};

  Map<String, List<String>> _serverErrors(BillingSettingsState state) {
    final details = state.saveFailure?.fieldErrors ?? const {};
    return {
      for (final entry in details.entries)
        entry.key: entry.value is List
            ? [for (final m in entry.value as List) m.toString()]
            : [entry.value.toString()],
    };
  }

  Widget _field(
    TextEditingController controller,
    String label,
    List<String>? errors, {
    String? prefix,
    String? suffix,
  }) {
    return SizedBox(
      width: 260,
      child: TextField(
        controller: controller,
        enabled: !_isSaving,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          prefixText: prefix,
          suffixText: suffix,
          errorText: errors == null || errors.isEmpty
              ? null
              : errors.join('\n'),
          errorMaxLines: 3,
        ),
      ),
    );
  }

  Widget _errorLine(String message) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      message,
      style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
    ),
  );
}
