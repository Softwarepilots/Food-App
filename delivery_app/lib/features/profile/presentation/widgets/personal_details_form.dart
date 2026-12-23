import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../auth/data/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/presentation/widgets/gender_selector.dart';
import 'profile_sheet.dart';

/// Personal Details: name and gender are editable (#8); the phone number is the Pilot's
/// login, so it is shown read-only and changes go through Support.
class PersonalDetailsForm extends ConsumerStatefulWidget {
  final UserModel user;

  const PersonalDetailsForm({super.key, required this.user});

  @override
  ConsumerState<PersonalDetailsForm> createState() =>
      _PersonalDetailsFormState();
}

class _PersonalDetailsFormState extends ConsumerState<PersonalDetailsForm> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(
    text: widget.user.fullName,
  );
  late String? _gender = widget.user.gender;
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await ref
          .read(authProvider.notifier)
          .updateProfile(
            fullName: _nameController.text.trim(),
            gender: _gender,
          );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Profile updated')));
    } catch (e) {
      if (mounted) setState(() => _error = Failure.fromException(e).message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            validator: Validators.fullName,
            decoration: const InputDecoration(
              labelText: 'Full name',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 16),
          Text('Gender', style: AppTextStyles.labelLarge),
          const SizedBox(height: 8),
          GenderSelector(
            value: _gender,
            onLight: true,
            onChanged: (g) => setState(() => _gender = g),
          ),
          const SizedBox(height: 16),
          ProfileDetailLine(
            label: 'Phone number',
            value: widget.user.phoneNumber,
          ),
          Text(
            'To change your phone number, contact Support.',
            style: AppTextStyles.caption,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
            ),
          ],
          const SizedBox(height: 20),
          AppButton(label: 'Save', onPressed: _save, isLoading: _isSaving),
        ],
      ),
    );
  }
}
