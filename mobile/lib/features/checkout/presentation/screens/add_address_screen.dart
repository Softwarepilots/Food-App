import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/models/address_model.dart';
import '../../data/models/place_address_model.dart';
import '../providers/address_provider.dart';
import '../providers/location_picker_provider.dart';
import '../widgets/location_confirm_card.dart';
import '../widgets/location_picker_map.dart';

/// C13 Add Address, in two steps: (1) put the pin on the door on a full-screen map
/// that starts on the customer's live location, then (2) add the house / flat number
/// and landmark the map can't know. The pin's area pre-fills the rest.
class AddAddressScreen extends ConsumerStatefulWidget {
  const AddAddressScreen({super.key});

  @override
  ConsumerState<AddAddressScreen> createState() => _AddAddressScreenState();
}

// Must match the backend's `AddressLabel` choices (home/work/other) exactly —
// the API rejects any other value with a 400.
const _labelOptions = [
  (code: 'home', display: 'Home', icon: Icons.home_outlined),
  (code: 'work', display: 'Work', icon: Icons.work_outline),
  (code: 'other', display: 'Other', icon: Icons.location_on_outlined),
];

class _AddAddressScreenState extends ConsumerState<AddAddressScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _showDetails = false;
  String _label = 'home';
  final _houseController = TextEditingController();
  final _buildingController = TextEditingController();
  final _areaController = TextEditingController();
  final _landmarkController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _pincodeController = TextEditingController();

  bool _isSaving = false;

  @override
  void dispose() {
    for (final c in [
      _houseController,
      _buildingController,
      _areaController,
      _landmarkController,
      _cityController,
      _stateController,
      _pincodeController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Pre-fills the details from the map pin. A new pin replaces the area, city, state
  /// and pincode (the customer moved), but never what only they know: the house
  /// number is filled only when empty, and building and landmark are never touched.
  void _fillFrom(PlaceAddressModel place) {
    void set(TextEditingController c, String? v) {
      if (v != null && v.isNotEmpty) c.text = v;
    }

    if (_houseController.text.trim().isEmpty) {
      set(_houseController, place.houseNumber);
    }
    set(_areaController, place.area);
    set(_cityController, place.city);
    set(_stateController, place.state);
    set(_pincodeController, place.pincode);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final pin = ref.read(locationPickerProvider);
    setState(() => _isSaving = true);
    try {
      final lines = AddressModel.composeLines(
        house: _houseController.text,
        building: _buildingController.text,
        area: _areaController.text,
        landmark: _landmarkController.text,
      );
      final address = AddressModel(
        id: '',
        label: _label,
        addressLine1: lines.line1,
        addressLine2: lines.line2,
        city: _cityController.text.trim(),
        state: _stateController.text.trim(),
        pincode: _pincodeController.text.trim(),
        // numeric(9,6) in the DB: round here so the saved point is exactly what was sent.
        latitude: double.parse(pin.latitude.toStringAsFixed(6)),
        longitude: double.parse(pin.longitude.toStringAsFixed(6)),
        isDefault: false,
      );
      await ref.read(addressListProvider.notifier).createAddress(address);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      final failure = Failure.fromException(e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Watching keeps the picker (and its looked-up area) alive across both steps.
    final picker = ref.watch(locationPickerProvider);
    ref.listen(locationPickerProvider.select((s) => s.place), (_, place) {
      if (place != null) _fillFrom(place);
    });

    return PopScope(
      // Back from the details goes to the map, like the system back button would expect.
      canPop: !_showDetails,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _showDetails = false);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_showDetails ? 'Add address details' : 'Select location'),
        ),
        body: _showDetails
            ? _details(picker)
            : Column(
                children: [
                  const Expanded(child: LocationPickerMap()),
                  LocationConfirmCard(
                    onConfirm: () => setState(() => _showDetails = true),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _details(LocationPickerState picker) {
    final place = picker.place;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PinnedLocationTile(
              title: place?.title ?? 'Pinned location',
              subtitle: place?.subtitle ?? '',
              onChange: () => setState(() => _showDetails = false),
            ),
            const SizedBox(height: 8),
            Text(
              'A detailed address helps the rider reach your door.',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _houseController,
              label: 'House / Flat / Floor no.',
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  Validators.required(v, fieldName: 'House / Flat no.'),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _buildingController,
              label: 'Apartment / Building name (optional)',
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _areaController,
              label: 'Area / Street / Locality',
              textInputAction: TextInputAction.next,
              validator: (v) => Validators.required(v, fieldName: 'Area'),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _landmarkController,
              label: 'Landmark (optional)',
              hint: 'e.g. Near the bus stand',
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppTextField(
                    controller: _cityController,
                    label: 'City',
                    validator: (v) => Validators.required(v, fieldName: 'City'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppTextField(
                    controller: _pincodeController,
                    label: 'Pincode',
                    keyboardType: TextInputType.number,
                    validator: Validators.pincode,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _stateController,
              label: 'State',
              validator: (v) => Validators.required(v, fieldName: 'State'),
            ),
            const SizedBox(height: 24),
            Text('Save address as', style: AppTextStyles.bodyMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final option in _labelOptions)
                  ChoiceChip(
                    avatar: Icon(option.icon, size: 18),
                    label: Text(option.display),
                    selected: _label == option.code,
                    onSelected: (_) => setState(() => _label = option.code),
                  ),
              ],
            ),
            const SizedBox(height: 32),
            AppButton(
              label: 'Save address',
              isLoading: _isSaving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

/// The confirmed pin at the top of the details step, with a way back to the map.
class _PinnedLocationTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onChange;

  const _PinnedLocationTile({
    required this.title,
    required this.subtitle,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.chipBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(
          children: [
            const Icon(Icons.location_on, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            TextButton(onPressed: onChange, child: const Text('Change')),
          ],
        ),
      ),
    );
  }
}
