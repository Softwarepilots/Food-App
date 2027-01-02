import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../providers/restaurant_provider.dart';
import '../widgets/schedule_widgets.dart';

/// Additional Options (Jan 2027 design): Holiday Schedule and Special Timings (#130-#132),
/// Temporary Closure and Busy Mode (#133), Auto Close After Hours (always on: the server never
/// takes orders outside business hours) and a shortcut to mark dishes unavailable. The
/// switches save straight away.
class AdditionalOptionsScreen extends ConsumerStatefulWidget {
  final String restaurantId;

  const AdditionalOptionsScreen({super.key, required this.restaurantId});

  @override
  ConsumerState<AdditionalOptionsScreen> createState() =>
      _AdditionalOptionsScreenState();
}

class _AdditionalOptionsScreenState
    extends ConsumerState<AdditionalOptionsScreen> {
  bool _isSaving = false;

  static const busyChoices = [15, 30, 45, 60];

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSaving = true);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(Failure.fromException(e).message)),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _toggleClosure(bool on) async {
    final notifier = ref.read(myRestaurantProvider.notifier);
    if (!on) {
      return _run(() => notifier.setClosedUntil(null), 'Restaurant reopened');
    }
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 89)),
      helpText: 'Reopen on',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      helpText: 'Reopen at',
    );
    if (time == null || !mounted) return;
    final until = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    if (!until.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a reopening time in the future.')),
      );
      return;
    }
    await _run(
      () => notifier.setClosedUntil(until),
      'Closed until ${Formatters.dateTime(until)}',
    );
  }

  Future<void> _toggleBusy(bool on) async {
    final notifier = ref.read(myRestaurantProvider.notifier);
    if (!on) {
      return _run(() => notifier.setBusy(null), 'Taking orders again');
    }
    final minutes = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Stop new orders for',
                style: AppTextStyles.titleMedium,
              ),
            ),
            for (final m in busyChoices)
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text('$m minutes'),
                onTap: () => Navigator.of(context).pop(m),
              ),
          ],
        ),
      ),
    );
    if (minutes == null) return;
    await _run(
      () => notifier.setBusy(minutes),
      'Busy Mode on for $minutes minutes',
    );
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = ref.watch(myRestaurantProvider).valueOrNull;
    final now = DateTime.now();
    final closedUntil = restaurant?.closedUntil;
    final busyUntil = restaurant?.busyUntil;
    final closed = closedUntil != null && closedUntil.isAfter(now);
    final busy = busyUntil != null && busyUntil.isAfter(now);

    Widget toggle(Key key, bool value, ValueChanged<bool>? onChanged) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(
          key: key,
          value: value,
          activeThumbColor: AppColors.surface,
          activeTrackColor: AppColors.primary,
          onChanged: _isSaving ? null : onChanged,
        ),
        if (value)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'On',
              style: AppTextStyles.caption.copyWith(
                color: AppColors.surface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const BrandedHeader(title: 'Additional\nOptions'),
      body: restaurant == null
          ? const LoadingIndicator()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                OptionRow(
                  key: const Key('option-holidays'),
                  icon: Icons.event_busy_rounded,
                  title: 'Holiday Schedule',
                  subtitle: 'Set holidays or special dates you are closed',
                  onTap: () => context.push(
                    RoutePaths.specialDays(holidays: true),
                    extra: widget.restaurantId,
                  ),
                ),
                const SizedBox(height: 10),
                OptionRow(
                  key: const Key('option-timings'),
                  icon: Icons.more_time_rounded,
                  title: 'Special Timings',
                  subtitle:
                      'Set different timings for specific days (e.g. Festival, Event)',
                  onTap: () => context.push(
                    RoutePaths.specialDays(holidays: false),
                    extra: widget.restaurantId,
                  ),
                ),
                const SizedBox(height: 10),
                OptionRow(
                  icon: Icons.pause_circle_filled_rounded,
                  title: 'Temporary Closure',
                  subtitle: closed
                      ? 'Closed until ${Formatters.dateTime(closedUntil)}'
                      : 'Close restaurant for a period',
                  trailing: toggle(
                    const Key('option-closure'),
                    closed,
                    _toggleClosure,
                  ),
                ),
                const SizedBox(height: 10),
                OptionRow(
                  icon: Icons.bolt_rounded,
                  title: 'Busy Mode',
                  subtitle: busy
                      ? 'No new orders until ${Formatters.time(busyUntil)}'
                      : 'Temporarily stop new orders',
                  trailing: toggle(const Key('option-busy'), busy, _toggleBusy),
                ),
                const SizedBox(height: 10),
                OptionRow(
                  icon: Icons.room_service_rounded,
                  title: 'Auto Close After Hours',
                  subtitle:
                      'Always on: orders stop automatically outside business hours',
                  trailing: toggle(const Key('option-auto-close'), true, null),
                ),
                const SizedBox(height: 10),
                OptionRow(
                  icon: Icons.no_food_rounded,
                  title: 'Mark Items Unavailable',
                  subtitle: 'Hide unavailable menu items',
                  onTap: () => context.go(RoutePaths.menu),
                ),
                const SizedBox(height: 20),
                AppButton(
                  label: 'Done',
                  icon: Icons.check_rounded,
                  onPressed: () => context.pop(),
                ),
                const SizedBox(height: 8),
                Text(
                  'Changes here save as soon as you switch them.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption,
                ),
              ],
            ),
    );
  }
}
