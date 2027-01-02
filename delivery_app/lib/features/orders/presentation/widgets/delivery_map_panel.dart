import 'dart:async';

import 'pilot_card_decoration.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../providers/location_sharing_provider.dart';

/// The time pill over the navigation map. Orders carry no pickup timestamp (#41 moves
/// them straight to out_for_delivery without one in the API), so this counts from when
/// the screen opened rather than from pickup.
class ElapsedTimePill extends StatefulWidget {
  const ElapsedTimePill({super.key});

  @override
  State<ElapsedTimePill> createState() => _ElapsedTimePillState();
}

class _ElapsedTimePillState extends State<ElapsedTimePill> {
  final _started = DateTime.now();
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = DateTime.now().difference(_started);
    final minutes = elapsed.inMinutes.toString().padLeft(2, '0');
    final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.primaryDeep,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.secondary, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.timer_outlined,
            color: AppColors.secondary,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(
            '$minutes:$seconds',
            style: AppTextStyles.titleMedium.copyWith(color: AppColors.surface),
          ),
        ],
      ),
    );
  }
}

/// The bottom card on the navigation map: ETA (or the drop address when the order has no
/// estimate), the location-sharing status, and Call / Navigate / Chat / Mark delivered.
class DeliveryMapPanel extends StatelessWidget {
  final int? etaMinutes;

  /// Where the Pilot is heading: the drop address, or the restaurant's before pickup.
  final String dropAddress;

  /// "Drop at", or "Pick up at" before pickup.
  final String destinationLabel;
  final LocationSharingState sharing;
  final bool isThisOrder;
  final VoidCallback onAllow;
  final VoidCallback? onCall;
  final VoidCallback? onNavigate;
  final VoidCallback onChat;

  /// Null once the order is no longer out for delivery.
  final VoidCallback? onMarkDelivered;
  final bool isDelivering;

  const DeliveryMapPanel({
    super.key,
    required this.etaMinutes,
    required this.dropAddress,
    this.destinationLabel = 'Drop at',
    required this.sharing,
    required this.isThisOrder,
    required this.onAllow,
    required this.onCall,
    required this.onNavigate,
    required this.onChat,
    required this.onMarkDelivered,
    required this.isDelivering,
  });

  (String, Color) get _sharingText {
    if (!isThisOrder) {
      return (
        'Location is shared only while this order is out for delivery.',
        AppColors.textSecondary,
      );
    }
    if (sharing.failure != null)
      return (sharing.failure!.message, AppColors.error);
    if (sharing.lastSharedAt != null) {
      return (
        'Sharing your location with the customer · updated ${Formatters.relative(sharing.lastSharedAt!)}',
        AppColors.success,
      );
    }
    return ('Finding your location…', AppColors.textSecondary);
  }

  @override
  Widget build(BuildContext context) {
    final (text, color) = _sharingText;
    return Container(
      decoration: pilotCardDecoration().copyWith(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    color: AppColors.error,
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: etaMinutes != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Arriving in',
                                style: AppTextStyles.bodySmall,
                              ),
                              Text(
                                '$etaMinutes min',
                                style: AppTextStyles.headlineLarge,
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                destinationLabel,
                                style: AppTextStyles.bodySmall,
                              ),
                              Text(
                                dropAddress.isEmpty
                                    ? 'Location on the map'
                                    : dropAddress,
                                style: AppTextStyles.titleMedium,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(text, style: AppTextStyles.caption.copyWith(color: color)),
              if (isThisOrder && sharing.needsPermission) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: onAllow,
                  icon: const Icon(Icons.my_location),
                  label: const Text('Allow location'),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (onCall != null) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onCall,
                        icon: const Icon(Icons.call_rounded),
                        label: const Text('Call'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onNavigate,
                      icon: const Icon(Icons.navigation_rounded),
                      label: const Text('Navigate'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onChat,
                      icon: const Icon(Icons.chat_bubble_outline_rounded),
                      label: const Text('Chat'),
                    ),
                  ),
                ],
              ),
              if (onMarkDelivered != null) ...[
                const SizedBox(height: 10),
                AppButton(
                  label: 'Mark delivered',
                  icon: Icons.check_circle_outline_rounded,
                  isLoading: isDelivering,
                  onPressed: onMarkDelivered,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
