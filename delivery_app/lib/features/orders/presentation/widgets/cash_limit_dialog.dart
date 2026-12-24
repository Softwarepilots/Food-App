import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The #41 error code for "you're holding too much COD cash to take another cash order".
const String cashLimitErrorCode = 'cash_limit';

/// Explains a #41 `cash_limit` refusal with the server's own message (it names the amount
/// held), which a SnackBar could hide too quickly. "Open Wallet" shows the cash held.
Future<void> showCashLimitDialog(BuildContext context, Failure failure) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(
        Icons.account_balance_wallet_outlined,
        color: AppColors.error,
      ),
      title: Text(
        'Cash limit reached',
        style: AppTextStyles.titleLarge,
        textAlign: TextAlign.center,
      ),
      content: Text(failure.message, style: AppTextStyles.bodyMedium),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            context.push(RoutePaths.wallet);
          },
          child: const Text('Open Wallet'),
        ),
      ],
    ),
  );
}
