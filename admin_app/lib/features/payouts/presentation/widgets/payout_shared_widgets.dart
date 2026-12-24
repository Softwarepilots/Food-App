import 'package:flutter/material.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';

/// A wallet balance, coloured by who owes whom: green = Garuda owes them, red = they owe Garuda.
class BalanceText extends StatelessWidget {
  final double balance;

  const BalanceText({super.key, required this.balance});

  @override
  Widget build(BuildContext context) {
    final owed = balance > 0;
    final owes = balance < 0;
    final color = owed
        ? AppColors.success
        : (owes ? AppColors.error : AppColors.textSecondary);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          Formatters.currency(balance.abs()),
          style: AppTextStyles.bodyMedium.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          owed ? 'Garuda owes them' : (owes ? 'Owes Garuda' : 'Settled'),
          style: AppTextStyles.caption.copyWith(color: color),
        ),
      ],
    );
  }
}

/// Previous / Next for the server-paged tables (#113, #115).
class PagerRow extends StatelessWidget {
  final int page;
  final bool hasMore;
  final bool isLoading;
  final ValueChanged<int> onPage;

  const PagerRow({
    super.key,
    required this.page,
    required this.hasMore,
    required this.isLoading,
    required this.onPage,
  });

  @override
  Widget build(BuildContext context) {
    if (page == 1 && !hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton.icon(
            onPressed: page > 1 && !isLoading ? () => onPage(page - 1) : null,
            icon: const Icon(Icons.chevron_left),
            label: const Text('Previous'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('Page $page', style: AppTextStyles.bodySmall),
          ),
          TextButton.icon(
            onPressed: hasMore && !isLoading ? () => onPage(page + 1) : null,
            icon: const Icon(Icons.chevron_right),
            label: const Text('Next'),
          ),
        ],
      ),
    );
  }
}

/// A red error line under a form, for messages that don't belong to one field.
class FormErrorLine extends StatelessWidget {
  final String message;

  const FormErrorLine(this.message, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      message,
      style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
    ),
  );
}

/// A server [Failure]'s `details` as `field → messages`, the shape the dialogs render.
Map<String, List<String>> fieldErrorsOf(Failure? failure) {
  final details = failure?.fieldErrors ?? const {};
  return {
    for (final entry in details.entries)
      entry.key: entry.value is List
          ? [for (final m in entry.value as List) m.toString()]
          : [entry.value.toString()],
  };
}

String? joinErrors(List<String>? errors) =>
    errors == null || errors.isEmpty ? null : errors.join('\n');
