import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/models/partner_profile_model.dart';
import '../../data/models/rider_document_model.dart';
import '../providers/partner_provider.dart';
import '../providers/rider_documents_provider.dart';
import '../widgets/document_upload_tile.dart';

/// Shown when the logged-in delivery partner has no profile yet — collects
/// vehicle details, identity documents, a live selfie and the bank account for payouts
/// before they can go online and see jobs.
class PartnerSetupScreen extends ConsumerStatefulWidget {
  const PartnerSetupScreen({super.key});

  @override
  ConsumerState<PartnerSetupScreen> createState() => _PartnerSetupScreenState();
}

class _PartnerSetupScreenState extends ConsumerState<PartnerSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _vehicleNumberController = TextEditingController();
  final _licenseNumberController = TextEditingController();
  final _accountController = TextEditingController();
  final _accountAgainController = TextEditingController();
  final _ifscController = TextEditingController();
  VehicleType _selectedVehicleType = VehicleType.motorcycle;

  /// Aadhaar or Voter ID; null until the rider picks, so an already uploaded one is shown.
  RiderDocumentType? _identityType;
  int _uploadsRunning = 0;
  bool _showMissing = false;
  bool _isSubmitting = false;

  static final _accountPattern = RegExp(r'^[0-9]{9,18}$');
  static final _ifscPattern = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');

  @override
  void dispose() {
    _vehicleNumberController.dispose();
    _licenseNumberController.dispose();
    _accountController.dispose();
    _accountAgainController.dispose();
    _ifscController.dispose();
    super.dispose();
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  String? _account(String? v) =>
      _required(v) ?? (_accountPattern.hasMatch(v!.trim()) ? null : 'Enter 9 to 18 digits');

  // Nothing else can catch a mistyped account number before money goes to it.
  String? _accountAgain(String? v) =>
      _required(v) ?? (v!.trim() == _accountController.text.trim() ? null : "The account numbers don't match");

  String? _ifsc(String? v) =>
      _required(v) ?? (_ifscPattern.hasMatch(v!.trim().toUpperCase()) ? null : 'For example: SBIN0001234');

  static bool _hasAll(Set<RiderDocumentType> have) =>
      (have.contains(RiderDocumentType.aadhaar) || have.contains(RiderDocumentType.voterId)) &&
      have.containsAll(const [
        RiderDocumentType.panCard,
        RiderDocumentType.drivingLicence,
        RiderDocumentType.selfie,
      ]);

  Future<void> _submit() async {
    final uploaded = {for (final d in ref.read(riderDocumentsProvider).valueOrNull ?? const []) d.type};
    final formOk = _formKey.currentState!.validate();
    if (!_hasAll(uploaded.cast<RiderDocumentType>()) || !formOk) {
      setState(() => _showMissing = true);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Fill in the fields marked in red first.')));
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      await ref.read(myPartnerProfileProvider.notifier).createProfile(
            vehicleType: _selectedVehicleType.apiValue,
            vehicleNumber: _vehicleNumberController.text.trim(),
            licenseNumber: _licenseNumberController.text.trim(),
            accountNumber: _accountController.text.trim(),
            ifscCode: _ifscController.text.trim().toUpperCase(),
          );
    } catch (e) {
      if (!mounted) return;
      final failure = Failure.fromException(e);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
      setState(() => _isSubmitting = false);
      return;
    }
    // On success, deliberately leave the button disabled/loading rather than
    // resetting _isSubmitting: the router redirects away from this screen
    // once myPartnerProfileProvider updates, but that redirect isn't
    // synchronous with this callback returning — re-enabling the button in
    // that gap let an impatient second tap fire a duplicate create request.
  }

  Widget _chip(String label, {required bool selected, required VoidCallback onSelected}) {
    return ChoiceChip(
      label: Text(label),
      // The theme's grey label is unreadable on the maroon selected chip.
      labelStyle: AppTextStyles.bodySmall.copyWith(color: selected ? AppColors.surface : AppColors.textPrimary),
      checkmarkColor: AppColors.surface,
      selected: selected,
      onSelected: _isSubmitting ? null : (_) => onSelected(),
    );
  }

  Widget _documents(List<RiderDocumentModel> documents) {
    final byType = {for (final d in documents) d.type: d};
    final identity =
        _identityType ??
        (byType.containsKey(RiderDocumentType.voterId) && !byType.containsKey(RiderDocumentType.aadhaar)
            ? RiderDocumentType.voterId
            : RiderDocumentType.aadhaar);
    final hasIdentity =
        byType.containsKey(RiderDocumentType.aadhaar) || byType.containsKey(RiderDocumentType.voterId);

    Widget tile(RiderDocumentType type, {bool? showMissing}) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DocumentUploadTile(
        key: ValueKey(type),
        type: type,
        uploaded: byType[type],
        showMissing: showMissing ?? _showMissing,
        enabled: !_isSubmitting,
        onBusyChanged: (busy) => setState(() => _uploadsRunning += busy ? 1 : -1),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Identity proof', style: AppTextStyles.labelLarge),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          children: [
            for (final type in const [RiderDocumentType.aadhaar, RiderDocumentType.voterId])
              _chip(
                type.label,
                selected: identity == type,
                // Switching would drop the tile that is uploading.
                onSelected: () {
                  if (_uploadsRunning == 0) setState(() => _identityType = type);
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        tile(identity, showMissing: _showMissing && !hasIdentity),
        tile(RiderDocumentType.panCard),
        tile(RiderDocumentType.drivingLicence),
        tile(RiderDocumentType.selfie),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(riderDocumentsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up your rider profile'),
        automaticallyImplyLeading: false,
        actions: [
          // N1: otherwise a rider on the wrong account is stuck here. The router sends them to Login.
          TextButton(
            onPressed: _isSubmitting ? null : () => ref.read(authProvider.notifier).logout(),
            child: const Text('Log out'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add your vehicle, documents and bank account. An admin will verify them before you can start accepting deliveries.',
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 24),
                Text('Vehicle type', style: AppTextStyles.labelLarge),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final type in VehicleType.values)
                      _chip(
                        type.label,
                        selected: _selectedVehicleType == type,
                        onSelected: () => setState(() => _selectedVehicleType = type),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _vehicleNumberController,
                  textCapitalization: TextCapitalization.characters,
                  validator: _required,
                  decoration: const InputDecoration(labelText: 'Vehicle number', hintText: 'TN45AB1234'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _licenseNumberController,
                  textCapitalization: TextCapitalization.characters,
                  validator: _required,
                  decoration: const InputDecoration(labelText: 'License number'),
                ),
                const SizedBox(height: 28),
                Text('Documents', style: AppTextStyles.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Choose a clear photo of each card from your gallery, and take the selfie with your camera. Each one uploads straight away and only Garuda admins can see them.',
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                documents.when(
                  skipLoadingOnReload: true,
                  loading: () => const Padding(padding: EdgeInsets.all(24), child: LoadingIndicator()),
                  error: (error, _) => ErrorView(
                    failure: Failure.fromException(error),
                    onRetry: () => ref.invalidate(riderDocumentsProvider),
                  ),
                  data: _documents,
                ),
                const SizedBox(height: 12),
                Text('Bank account', style: AppTextStyles.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Your earnings are paid here. Use an account in your own name.',
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _accountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(18)],
                  enableSuggestions: false,
                  validator: _account,
                  decoration: const InputDecoration(labelText: 'Bank account number'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _accountAgainController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(18)],
                  enableSuggestions: false,
                  validator: _accountAgain,
                  decoration: const InputDecoration(labelText: 'Confirm bank account number'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _ifscController,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [LengthLimitingTextInputFormatter(11)],
                  validator: _ifsc,
                  decoration: const InputDecoration(labelText: 'IFSC code', hintText: 'SBIN0001234'),
                ),
                const SizedBox(height: 28),
                AppButton(
                  label: _uploadsRunning > 0 ? 'Uploading…' : 'Submit for verification',
                  onPressed: _uploadsRunning > 0 ? null : _submit,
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
