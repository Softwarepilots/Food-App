import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The maroon top of New Order Request: a gold bell over "New Order!".
class NewOrderBanner extends StatelessWidget {
  final VoidCallback onClose;

  const NewOrderBanner({super.key, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top,
        bottom: 16,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primaryDeep, AppColors.primary],
        ),
      ),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: IconButton(
              tooltip: 'Close',
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded, color: AppColors.surface),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                const SizedBox(height: 8),
                const Icon(
                  Icons.notifications_active_rounded,
                  color: AppColors.secondary,
                  size: 44,
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      color: AppColors.secondary,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'New Order!',
                      style: AppTextStyles.headlineLarge.copyWith(
                        color: AppColors.surface,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.auto_awesome,
                      color: AppColors.secondary,
                      size: 16,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Delivery within N mins", only built when the order carries a server estimate.
class DeliveryWithinChip extends StatelessWidget {
  final int minutes;

  const DeliveryWithinChip({super.key, required this.minutes});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.chipBackground,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule_rounded, color: AppColors.textPrimary),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Delivery within', style: AppTextStyles.caption),
              Text(
                '$minutes min${minutes == 1 ? '' : 's'}',
                style: AppTextStyles.titleMedium,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Red Decline and gold Accept, side by side. Accept shows a spinner while #41 runs.
class DeclineAcceptButtons extends StatelessWidget {
  final bool isAccepting;
  final VoidCallback onDecline;
  final VoidCallback onAccept;

  const DeclineAcceptButtons({
    super.key,
    required this.isAccepting,
    required this.onDecline,
    required this.onAccept,
  });

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: isAccepting ? null : onDecline,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: AppColors.surface,
                shape: shape,
              ),
              icon: const Icon(Icons.close_rounded),
              label: Text('Decline', style: AppTextStyles.button),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: isAccepting ? null : onAccept,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: AppColors.primaryDeep,
                disabledBackgroundColor: AppColors.secondary.withValues(
                  alpha: 0.6,
                ),
                shape: shape,
              ),
              icon: isAccepting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppColors.primaryDeep,
                      ),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(
                'Accept',
                style: AppTextStyles.button.copyWith(
                  color: AppColors.primaryDeep,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
