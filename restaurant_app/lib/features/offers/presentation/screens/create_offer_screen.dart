import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../data/models/coupon_model.dart';
import '../providers/create_offer_provider.dart';
import '../widgets/offer_preview_banner.dart';

/// Create Offer (#100): a coupon valid only on this restaurant's orders. Pops `true` once
/// created; Discount Coupons reloads itself.
class CreateOfferScreen extends ConsumerStatefulWidget {
  const CreateOfferScreen({super.key});

  @override
  ConsumerState<CreateOfferScreen> createState() => _CreateOfferScreenState();
}

class _CreateOfferScreenState extends ConsumerState<CreateOfferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _valueController = TextEditingController();
  final _minOrderController = TextEditingController();
  final _maxDiscountController = TextEditingController();
  DiscountType _type = DiscountType.percentage;
  DateTime? _validUntil;

  @override
  void initState() {
    super.initState();
    // The preview banner follows the discount as it is typed.
    _valueController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _codeController.dispose();
    _valueController.dispose();
    _minOrderController.dispose();
    _maxDiscountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _validUntil ?? today.add(const Duration(days: 30)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365 * 2)),
    );
    if (picked != null) setState(() => _validUntil = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    double? parse(TextEditingController c) => double.tryParse(c.text.trim());
    final draft = CouponDraft(
      code: _codeController.text.trim().toUpperCase(),
      discountType: _type,
      discountValue: parse(_valueController)!,
      maxDiscountAmount: _type == DiscountType.percentage
          ? parse(_maxDiscountController)
          : null,
      minOrderValue: parse(_minOrderController) ?? 0,
      validUntilDate: _validUntil,
    );
    final ok = await ref.read(createOfferProvider.notifier).submit(draft);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      messenger.showSnackBar(
        SnackBar(content: Text('Offer ${draft.code} created')),
      );
      Navigator.of(context).pop(true);
      return;
    }
    final failure = ref.read(createOfferProvider).failure;
    if (failure != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(createOfferProvider);
    String? serverError(String field) =>
        OfferFormRules.serverError(state.failure, field);
    final isPercent = _type == DiscountType.percentage;

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Create Offers'),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              OfferPreviewBanner(
                type: _type,
                value: double.tryParse(_valueController.text.trim()),
              ),
              const SizedBox(height: 20),
              _Label('Offer Type'),
              DropdownButtonFormField<DiscountType>(
                key: const Key('offer-type'),
                isExpanded: true,
                initialValue: _type,
                items: [
                  for (final t in DiscountType.values)
                    DropdownMenuItem(value: t, child: Text(t.label)),
                ],
                onChanged: (t) => setState(() => _type = t ?? _type),
              ),
              const SizedBox(height: 16),
              _Label('Discount Value'),
              TextFormField(
                key: const Key('offer-value'),
                controller: _valueController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: InputDecoration(
                  hintText: isPercent ? 'e.g. 30' : 'e.g. 100',
                  prefixIcon: const Icon(Icons.sell_outlined, size: 20),
                  suffixText: isPercent ? '%' : AppConstants.currencySymbol,
                  errorText: serverError('discount_value'),
                ),
                validator: (v) => OfferFormRules.discountValue(v, _type),
              ),
              if (isPercent) ...[
                const SizedBox(height: 16),
                _Label('Maximum Discount (optional)'),
                TextFormField(
                  key: const Key('offer-max'),
                  controller: _maxDiscountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: InputDecoration(
                    hintText: 'No cap',
                    prefixText: '${AppConstants.currencySymbol} ',
                    errorText: serverError('max_discount_amount'),
                  ),
                  validator: OfferFormRules.optionalAmount,
                ),
              ],
              const SizedBox(height: 16),
              _Label('Coupon Code'),
              TextFormField(
                key: const Key('offer-code'),
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  hintText: 'e.g. FLAT30',
                  prefixIcon: const Icon(
                    Icons.confirmation_number_outlined,
                    size: 20,
                  ),
                  errorText: serverError('code'),
                ),
                validator: OfferFormRules.code,
              ),
              const SizedBox(height: 16),
              _Label('Minimum Order (optional)'),
              TextFormField(
                key: const Key('offer-min'),
                controller: _minOrderController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: InputDecoration(
                  hintText: '0',
                  prefixText: '${AppConstants.currencySymbol} ',
                  errorText: serverError('min_order_value'),
                ),
                validator: (v) =>
                    OfferFormRules.optionalAmount(v, allowZero: true),
              ),
              const SizedBox(height: 16),
              _Label('Valid Till'),
              InputDecorator(
                decoration: InputDecoration(
                  prefixIcon: const Icon(
                    Icons.calendar_month_outlined,
                    size: 20,
                  ),
                  errorText: serverError('valid_until'),
                  suffixIcon: _validUntil == null
                      ? null
                      : IconButton(
                          tooltip: 'No end date',
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => setState(() => _validUntil = null),
                        ),
                ),
                child: InkWell(
                  key: const Key('offer-valid-till'),
                  onTap: _pickDate,
                  child: Text(
                    _validUntil == null
                        ? 'No end date (tap to pick)'
                        : Formatters.date(_validUntil!),
                    style: AppTextStyles.bodyLarge.copyWith(
                      color: _validUntil == null
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              AppButton(
                label: 'Create Offer',
                isLoading: state.isSubmitting,
                onPressed: state.isSubmitting ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;

  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: AppTextStyles.labelLarge),
  );
}
