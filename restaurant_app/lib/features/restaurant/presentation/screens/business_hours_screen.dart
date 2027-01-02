import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/schedule_model.dart';
import '../providers/restaurant_provider.dart';
import '../widgets/schedule_widgets.dart';

/// Business Hours (Jan 2027 design): Breakfast / Lunch / Evening / Dinner slots with their
/// times and switches, the weekdays they apply to, and a link to Additional Options. Saved
/// together with #129; the server then only takes orders inside an enabled slot on an open day.
class BusinessHoursScreen extends ConsumerStatefulWidget {
  final String restaurantId;

  const BusinessHoursScreen({super.key, required this.restaurantId});

  @override
  ConsumerState<BusinessHoursScreen> createState() =>
      _BusinessHoursScreenState();
}

class _BusinessHoursScreenState extends ConsumerState<BusinessHoursScreen> {
  ScheduleModel? _draft;
  bool _isSaving = false;

  Future<void> _pickTime(int index, {required bool opening}) async {
    final slot = _draft!.slots[index];
    final current = opening ? slot.openingTime : slot.closingTime;
    final parts = current.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 9,
        minute: int.tryParse(parts[1]) ?? 0,
      ),
      helpText: '${slot.name} ${opening ? 'opens' : 'closes'} at',
    );
    if (picked == null || !mounted) return;
    final hhmm =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    _updateSlot(
      index,
      opening
          ? slot.copyWith(openingTime: hhmm)
          : slot.copyWith(closingTime: hhmm),
    );
  }

  void _updateSlot(int index, HourSlotModel slot) {
    final slots = [..._draft!.slots]..[index] = slot;
    setState(() => _draft = _draft!.copyWith(slots: slots));
  }

  void _toggleDay(int day) {
    final days = {..._draft!.openDays};
    days.contains(day) ? days.remove(day) : days.add(day);
    setState(() => _draft = _draft!.copyWith(openDays: days));
  }

  /// The same rules the server checks, said before the request.
  String? _problem(ScheduleModel draft) {
    if (!draft.slots.any((s) => s.isEnabled)) {
      return 'Turn on at least one time slot.';
    }
    for (final s in draft.slots) {
      if (s.isEnabled && !s.isValidSpan) {
        return '${s.name}: closing time must be after opening time.';
      }
    }
    return null;
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final problem = _problem(draft);
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    setState(() => _isSaving = true);
    try {
      await ref
          .read(scheduleProvider(widget.restaurantId).notifier)
          .save(draft);
      messenger.showSnackBar(
        const SnackBar(content: Text('Business hours saved')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(Failure.fromException(e).message)),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheduleAsync = ref.watch(scheduleProvider(widget.restaurantId));
    final restaurant = ref.watch(myRestaurantProvider).valueOrNull;
    // Before the first edit, follow the server's copy (cached first, then fresh).
    final draft = _draft ?? scheduleAsync.valueOrNull;

    final Widget body;
    if (draft != null) {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: scheduleCardDecoration(color: AppColors.cream),
            child: Row(
              children: [
                const Icon(
                  Icons.storefront_rounded,
                  size: 46,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Restaurant Availability',
                        style: AppTextStyles.titleMedium.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                      Text(
                        'Enable the time slots when your restaurant is open for orders.',
                        style: AppTextStyles.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (restaurant != null)
                  OpenPill(isOpen: restaurant.displayStatus == 'open'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < draft.slots.length; i++) ...[
            SlotCard(
              key: Key('slot-${draft.slots[i].slot}'),
              slot: draft.slots[i],
              onToggle: (on) {
                _draft ??= draft;
                _updateSlot(i, draft.slots[i].copyWith(isEnabled: on));
              },
              onPickOpening: () {
                _draft ??= draft;
                _pickTime(i, opening: true);
              },
              onPickClosing: () {
                _draft ??= draft;
                _pickTime(i, opening: false);
              },
            ),
            const SizedBox(height: 10),
          ],
          Container(
            padding: const EdgeInsets.all(14),
            decoration: scheduleCardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Open days',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  'The slots above apply on these days. Other days are closed.',
                  style: AppTextStyles.bodySmall,
                ),
                const SizedBox(height: 10),
                OpenDaysPicker(
                  openDays: draft.openDays,
                  onToggle: (d) {
                    _draft ??= draft;
                    _toggleDay(d);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          OptionRow(
            key: const Key('additional-options'),
            icon: Icons.calendar_month_rounded,
            title: 'Additional Options',
            subtitle: 'Set holidays, temporary closure or special timings',
            color: AppColors.primary.withValues(alpha: 0.06),
            onTap: () => context.push(
              RoutePaths.additionalOptions,
              extra: widget.restaurantId,
            ),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: 'Save Business Hours',
            icon: Icons.save_rounded,
            onPressed: _save,
            isLoading: _isSaving,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.info_rounded,
                color: AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Customers will only be able to order during your enabled time slots.',
                  style: AppTextStyles.bodySmall.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    } else if (scheduleAsync.hasError) {
      body = ErrorView(
        failure: Failure.fromException(scheduleAsync.error!),
        onRetry: () => ref.invalidate(scheduleProvider(widget.restaurantId)),
      );
    } else {
      body = const LoadingIndicator();
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const BrandedHeader(title: 'Restaurant\nBusiness Hours'),
      body: body,
    );
  }
}
