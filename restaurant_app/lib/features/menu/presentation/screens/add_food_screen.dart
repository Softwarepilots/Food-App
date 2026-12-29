import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/food_model.dart';
import '../providers/menu_provider.dart';

/// Add Dish (#22) or, with a [food], Edit Dish (#126). [veg] is the Menu tab it was opened
/// from (or the dish's own group when editing): the Type box only offers that group's types.
class AddFoodScreen extends ConsumerStatefulWidget {
  final String restaurantId;
  final bool veg;
  final FoodModel? food;

  const AddFoodScreen({
    super.key,
    required this.restaurantId,
    this.veg = true,
    this.food,
  });

  @override
  ConsumerState<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends ConsumerState<AddFoodScreen> {
  static const _typeLabels = {
    'veg': 'Vegetarian',
    'vegan': 'Vegan',
    'non_veg': 'Non-Vegetarian',
    'egg': 'Contains Egg',
  };

  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.food?.name);
  late final _descriptionController = TextEditingController(
    text: widget.food?.description,
  );
  late final _priceController = TextEditingController(text: _initialPrice());
  late final List<String> _types = foodTypesFor(
    veg: widget.food?.isVeg ?? widget.veg,
  );
  late String _foodType = _types.contains(widget.food?.foodType)
      ? widget.food!.foodType
      : _types.first;
  bool _isSubmitting = false;

  bool get _isEditing => widget.food != null;

  /// Whole prices show without decimals; an old paise price stays as it is so the
  /// validator asks the owner to round it rather than the form changing it silently.
  String? _initialPrice() {
    final price = widget.food?.basePrice;
    if (price == null) return null;
    return price == price.roundToDouble()
        ? price.toInt().toString()
        : price.toString();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    final notifier = ref.read(menuProvider(widget.restaurantId).notifier);
    final name = _nameController.text.trim();
    final price = int.parse(_priceController.text.trim()).toDouble();
    final description = _descriptionController.text.trim();
    try {
      if (_isEditing) {
        await notifier.updateFood(
          foodId: widget.food!.id,
          name: name,
          basePrice: price,
          foodType: _foodType,
          description: description,
        );
      } else {
        await notifier.addFood(
          name: name,
          basePrice: price,
          foodType: _foodType,
          description: description,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      final failure = Failure.fromException(e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit dish' : 'Add dish')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: const InputDecoration(labelText: 'Dish name'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _priceController,
                  keyboardType: TextInputType.number,
                  // Whole rupees, at most 4 digits: letters, symbols and "." can't be typed.
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  validator: validateDishPrice,
                  decoration: const InputDecoration(
                    labelText: 'Price (₹)',
                    helperText: 'Whole rupees, up to 4 digits',
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _foodType,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [
                    for (final type in _types)
                      DropdownMenuItem(
                        value: type,
                        child: Text(_typeLabels[type]!),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _foodType = value ?? _types.first),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 2,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: 20),
                AppButton(
                  label: _isEditing ? 'Save changes' : 'Add dish',
                  onPressed: _submit,
                  isLoading: _isSubmitting,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
