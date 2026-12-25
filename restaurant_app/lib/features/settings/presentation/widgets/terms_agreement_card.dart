import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// One "I have read and agree to …" line. [onRead] opens the policy it names, if that
/// isn't the page the card sits on.
class AgreementCheck {
  final String label;
  final VoidCallback? onRead;

  const AgreementCheck(this.label, {this.onRead});
}

/// "GARUDA · Terms & Conditions Agreement" card shown at the end of the terms when they must
/// be accepted: one round, unticked checkbox per [checks] line. The parent keeps [values].
class TermsAgreementCard extends StatelessWidget {
  final List<AgreementCheck> checks;
  final List<bool> values;
  final void Function(int index, bool value) onChanged;

  const TermsAgreementCard({
    super.key,
    required this.checks,
    required this.values,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'GARUDA',
            style: AppTextStyles.headlineSmall.copyWith(
              color: AppColors.secondaryDark,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Terms & Conditions Agreement',
            style: AppTextStyles.titleLarge.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Please read and accept the following policies to continue.',
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < checks.length; i++)
            _CheckRow(
              check: checks[i],
              value: values[i],
              onChanged: (value) => onChanged(i, value),
            ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  final AgreementCheck check;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _CheckRow({
    required this.check,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              shape: const CircleBorder(),
              side: const BorderSide(color: AppColors.border, width: 1.5),
              activeColor: AppColors.primary,
              checkColor: AppColors.surface,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      check.label,
                      style: AppTextStyles.bodyLarge.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (check.onRead != null)
                      GestureDetector(
                        onTap: check.onRead,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Read it',
                            style: AppTextStyles.labelLarge.copyWith(
                              color: AppColors.primary,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
