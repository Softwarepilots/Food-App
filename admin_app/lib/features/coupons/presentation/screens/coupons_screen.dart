import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/admin_page_header.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/coupon_model.dart';
import '../providers/coupon_admin_provider.dart';

class CouponsScreen extends ConsumerStatefulWidget {
  const CouponsScreen({super.key});

  @override
  ConsumerState<CouponsScreen> createState() => _CouponsScreenState();
}

class _CouponsScreenState extends ConsumerState<CouponsScreen> {
  String? _actingOnId;

  void _showError(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
  }

  Future<void> _openForm({CouponModel? coupon}) async {
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _CouponFormDialog(coupon: coupon),
    );
    if (body == null) return;
    try {
      if (coupon == null) {
        await ref.read(couponAdminListProvider.notifier).create(body);
      } else {
        await ref
            .read(couponAdminListProvider.notifier)
            .update(coupon.id, body);
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _toggleActive(CouponModel coupon) async {
    setState(() => _actingOnId = coupon.id);
    try {
      await ref
          .read(couponAdminListProvider.notifier)
          .setActive(coupon, !coupon.isActive);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _actingOnId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(couponAdminListProvider);

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AdminPageHeader(
              title: 'Coupons & Offers',
              actions: [
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: () =>
                      ref.read(couponAdminListProvider.notifier).refresh(),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add),
                  label: const Text('New coupon'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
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

  Widget _buildBody(CouponAdminListState state) {
    if (state.isLoading && state.coupons.isEmpty) {
      return const LoadingIndicator();
    }
    if (state.failure != null && state.coupons.isEmpty) {
      return ErrorView(
        failure: state.failure!,
        onRetry: () => ref.read(couponAdminListProvider.notifier).refresh(),
      );
    }
    if (state.coupons.isEmpty) {
      return EmptyView(
        title: 'No coupons yet',
        message: 'Create a coupon so customers can apply it at Checkout.',
        icon: Icons.local_offer_outlined,
        action: FilledButton.icon(
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add),
          label: const Text('New coupon'),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => ref.read(couponAdminListProvider.notifier).refresh(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Code')),
            DataColumn(label: Text('Discount')),
            DataColumn(label: Text('Min order')),
            DataColumn(label: Text('Usage')),
            DataColumn(label: Text('Valid until')),
            DataColumn(label: Text('Active')),
            DataColumn(label: Text('Actions')),
          ],
          rows: [
            for (final coupon in state.coupons)
              DataRow(
                cells: [
                  DataCell(
                    Text(
                      coupon.code,
                      style: AppTextStyles.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  DataCell(
                    Text(
                      coupon.isPercentage
                          ? '${coupon.discountValue.toStringAsFixed(0)}%'
                                '${coupon.maxDiscountAmount != null ? ' (up to ${Formatters.currency(coupon.maxDiscountAmount!)})' : ''}'
                          : Formatters.currency(coupon.discountValue),
                    ),
                  ),
                  DataCell(Text(Formatters.currency(coupon.minOrderValue))),
                  DataCell(
                    Text(
                      coupon.usageLimit == null
                          ? '${coupon.timesUsed}'
                          : '${coupon.timesUsed}/${coupon.usageLimit}',
                    ),
                  ),
                  DataCell(
                    Text(
                      coupon.validUntil == null
                          ? 'No expiry'
                          : Formatters.date(coupon.validUntil!),
                    ),
                  ),
                  DataCell(
                    Switch(
                      value: coupon.isActive,
                      onChanged: _actingOnId == coupon.id
                          ? null
                          : (_) => _toggleActive(coupon),
                    ),
                  ),
                  DataCell(
                    TextButton(
                      onPressed: () => _openForm(coupon: coupon),
                      child: const Text('Edit'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _CouponFormDialog extends StatefulWidget {
  final CouponModel? coupon;

  const _CouponFormDialog({this.coupon});

  @override
  State<_CouponFormDialog> createState() => _CouponFormDialogState();
}

class _CouponFormDialogState extends State<_CouponFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _description;
  late final TextEditingController _discountValue;
  late final TextEditingController _maxDiscount;
  late final TextEditingController _minOrderValue;
  late final TextEditingController _usageLimit;
  late String _discountType;
  DateTime? _validUntil;

  bool get _isEdit => widget.coupon != null;

  @override
  void initState() {
    super.initState();
    final c = widget.coupon;
    _code = TextEditingController(text: c?.code ?? '');
    _description = TextEditingController(text: c?.description ?? '');
    _discountValue = TextEditingController(
      text: c == null ? '' : _trim(c.discountValue),
    );
    _maxDiscount = TextEditingController(
      text: c?.maxDiscountAmount == null ? '' : _trim(c!.maxDiscountAmount!),
    );
    _minOrderValue = TextEditingController(text: _trim(c?.minOrderValue ?? 0));
    _usageLimit = TextEditingController(text: c?.usageLimit?.toString() ?? '');
    _discountType = c?.discountType ?? 'percentage';
    _validUntil = c?.validUntil;
  }

  String _trim(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void dispose() {
    _code.dispose();
    _description.dispose();
    _discountValue.dispose();
    _maxDiscount.dispose();
    _minOrderValue.dispose();
    _usageLimit.dispose();
    super.dispose();
  }

  Future<void> _pickValidUntil() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _validUntil ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked != null) setState(() => _validUntil = picked);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final body = <String, dynamic>{
      if (!_isEdit) 'code': _code.text.trim(),
      'description': _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      if (!_isEdit) 'discount_type': _discountType,
      'discount_value': double.parse(_discountValue.text),
      'max_discount_amount': _maxDiscount.text.trim().isEmpty
          ? null
          : double.parse(_maxDiscount.text),
      'min_order_value': _minOrderValue.text.trim().isEmpty
          ? 0
          : double.parse(_minOrderValue.text),
      'usage_limit': _usageLimit.text.trim().isEmpty
          ? null
          : int.parse(_usageLimit.text),
      'valid_until': _validUntil?.toIso8601String(),
    };
    Navigator.of(context).pop(body);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit coupon' : 'New coupon'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _code,
                  enabled: !_isEdit,
                  decoration: const InputDecoration(
                    labelText: 'Code',
                    hintText: 'WELCOME10',
                  ),
                  validator: (v) => (v == null || v.trim().length < 3)
                      ? 'At least 3 characters'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _discountType,
                  decoration: const InputDecoration(labelText: 'Discount type'),
                  items: const [
                    DropdownMenuItem(
                      value: 'percentage',
                      child: Text('Percentage off'),
                    ),
                    DropdownMenuItem(
                      value: 'flat',
                      child: Text('Flat amount off'),
                    ),
                  ],
                  onChanged: _isEdit
                      ? null
                      : (v) =>
                            setState(() => _discountType = v ?? _discountType),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _discountValue,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: _discountType == 'percentage'
                        ? 'Discount %'
                        : 'Discount amount (₹)',
                  ),
                  validator: (v) {
                    final value = double.tryParse(v ?? '');
                    if (value == null || value <= 0) {
                      return 'Enter a positive number';
                    }
                    if (_discountType == 'percentage' && value > 100) {
                      return 'Can\'t exceed 100%';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _maxDiscount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Max discount amount (optional, ₹)',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _minOrderValue,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Minimum order value (₹)',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _usageLimit,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Usage limit (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _validUntil == null
                            ? 'No expiry'
                            : 'Valid until ${Formatters.date(_validUntil!)}',
                        style: AppTextStyles.bodyMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: _pickValidUntil,
                      child: const Text('Pick date'),
                    ),
                    if (_validUntil != null)
                      IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _validUntil = null),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(_isEdit ? 'Save' : 'Create'),
        ),
      ],
    );
  }
}
