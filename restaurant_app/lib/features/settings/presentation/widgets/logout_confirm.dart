import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Asks before logging out (Profile and Settings), since a mis-tap would otherwise stop
/// the owner hearing about new orders and make them redo the phone OTP. The router sends
/// them to Login once the auth state flips.
Future<void> confirmLogout(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Log out?'),
      content: const Text(
        'You will stop receiving new orders on this phone until you log in again.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          child: const Text('Log out'),
        ),
      ],
    ),
  );
  if (confirmed == true) await ref.read(authProvider.notifier).logout();
}
