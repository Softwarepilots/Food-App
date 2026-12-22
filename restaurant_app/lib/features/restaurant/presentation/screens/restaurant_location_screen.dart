import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/place_address_model.dart';
import '../../data/models/restaurant_model.dart';
import '../providers/restaurant_provider.dart';
import '../widgets/location_field.dart';

/// R10 Settings → Restaurant location (#72): move the map pin and fix the address text.
/// The map opens on the saved pin; a new pin pre-fills Address and City.
class RestaurantLocationScreen extends ConsumerStatefulWidget {
  final RestaurantModel restaurant;

  const RestaurantLocationScreen({super.key, required this.restaurant});

  @override
  ConsumerState<RestaurantLocationScreen> createState() => _RestaurantLocationScreenState();
}

class _RestaurantLocationScreenState extends ConsumerState<RestaurantLocationScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _addressController = TextEditingController(text: widget.restaurant.addressLine);
  late final _cityController = TextEditingController(text: widget.restaurant.city);
  late PickedLocation? _pin = widget.restaurant.latitude == null || widget.restaurant.longitude == null
      ? null
      : PickedLocation(latitude: widget.restaurant.latitude!, longitude: widget.restaurant.longitude!);
  bool _isSaving = false;

  @override
  void dispose() {
    _addressController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  void _onPicked(PickedLocation picked) {
    _pin = picked;
    final place = picked.place;
    if (place == null) return;
    if (place.addressLine.isNotEmpty) _addressController.text = place.addressLine;
    if (place.city.isNotEmpty) _cityController.text = place.city;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final pin = _pin!;
    setState(() => _isSaving = true);
    try {
      await ref.read(myRestaurantProvider.notifier).updateLocation(
            addressLine: _addressController.text.trim(),
            city: _cityController.text.trim(),
            latitude: pin.latitude,
            longitude: pin.longitude,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Restaurant location saved')));
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Restaurant location')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Riders come to this pin for pickups, and customers see it on their map.',
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),
                LocationField(initialValue: _pin, onPicked: _onPicked),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _addressController,
                  validator: _required,
                  decoration: const InputDecoration(labelText: 'Address (shop no., street, area)'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _cityController,
                  validator: _required,
                  decoration: const InputDecoration(labelText: 'City'),
                ),
                const SizedBox(height: 28),
                AppButton(label: 'Save location', isLoading: _isSaving, onPressed: _save),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
