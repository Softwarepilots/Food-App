import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/schedule_model.dart';
import '../providers/restaurant_provider.dart';
import '../widgets/schedule_widgets.dart';

/// Holiday Schedule ([holidays] true: dates the restaurant is closed) or Special Timings
/// (other hours on a date). Both are rows of #130; a date replaces that day's usual hours.
class SpecialDaysScreen extends ConsumerWidget {
  final String restaurantId;
  final bool holidays;

  const SpecialDaysScreen({
    super.key,
    required this.restaurantId,
    required this.holidays,
  });

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      helpText: holidays ? 'Closed on' : 'Special timings on',
    );
    if (day == null || !context.mounted) return;
    final entry = await showDialog<SpecialDayModel>(
      context: context,
      builder: (_) => _SpecialDayDialog(day: day, holiday: holidays),
    );
    if (entry == null) return;
    try {
      await ref.read(specialDaysProvider(restaurantId).notifier).save(entry);
      messenger.showSnackBar(
        SnackBar(content: Text('Saved for ${Formatters.date(day)}')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(Failure.fromException(e).message)),
      );
    }
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    SpecialDayModel day,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(specialDaysProvider(restaurantId).notifier)
          .remove(day.day);
      messenger.showSnackBar(
        SnackBar(
          content: Text('${Formatters.date(day.day)}: usual hours again'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(Failure.fromException(e).message)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daysAsync = ref.watch(specialDaysProvider(restaurantId));
    final title = holidays ? 'Holiday\nSchedule' : 'Special\nTimings';

    final Widget body;
    final all = daysAsync.valueOrNull;
    if (all != null) {
      final days = all.where((d) => d.isClosed == holidays).toList();
      body = RefreshIndicator(
        onRefresh: () => ref.refresh(specialDaysProvider(restaurantId).future),
        child: days.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 80),
                  EmptyView(
                    title: holidays ? 'No holidays set' : 'No special timings',
                    message: holidays
                        ? 'Add the dates your restaurant is closed, e.g. Pongal.'
                        : 'Add different hours for a festival or event day.',
                    icon: holidays
                        ? Icons.event_busy_rounded
                        : Icons.more_time_rounded,
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                itemCount: days.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _DayTile(
                  day: days[i],
                  onDelete: () => _remove(context, ref, days[i]),
                ),
              ),
      );
    } else if (daysAsync.hasError) {
      body = ErrorView(
        failure: Failure.fromException(daysAsync.error!),
        onRetry: () => ref.invalidate(specialDaysProvider(restaurantId)),
      );
    } else {
      body = const LoadingIndicator();
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: BrandedHeader(title: title),
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-special-day'),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.surface,
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: Text(holidays ? 'Add holiday' : 'Add timings'),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  final SpecialDayModel day;
  final VoidCallback onDelete;

  const _DayTile({required this.day, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final hours = day.isClosed
        ? 'Closed all day'
        : '${Formatters.clock12(day.openingTime!)} – ${Formatters.clock12(day.closingTime!)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: scheduleCardDecoration(),
      child: Row(
        children: [
          Icon(
            day.isClosed ? Icons.event_busy_rounded : Icons.schedule_rounded,
            color: AppColors.primary,
            size: 32,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Formatters.date(day.day),
                  style: AppTextStyles.titleMedium.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                Text(hours, style: AppTextStyles.bodyMedium),
                if (day.note != null)
                  Text(day.note!, style: AppTextStyles.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
            color: AppColors.error,
          ),
        ],
      ),
    );
  }
}

/// The note (and, for special timings, the hours) for the picked date.
class _SpecialDayDialog extends StatefulWidget {
  final DateTime day;
  final bool holiday;

  const _SpecialDayDialog({required this.day, required this.holiday});

  @override
  State<_SpecialDayDialog> createState() => _SpecialDayDialogState();
}

class _SpecialDayDialogState extends State<_SpecialDayDialog> {
  final _note = TextEditingController();
  String _opening = '10:00';
  String _closing = '22:00';
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(bool opening) async {
    final parts = (opening ? _opening : _closing).split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(parts[0]),
        minute: int.parse(parts[1]),
      ),
    );
    if (t == null) return;
    final hhmm =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() => opening ? _opening = hhmm : _closing = hhmm);
  }

  void _submit() {
    final entry = SpecialDayModel(
      day: widget.day,
      isClosed: widget.holiday,
      openingTime: widget.holiday ? null : _opening,
      closingTime: widget.holiday ? null : _closing,
      note: _note.text,
    );
    if (!widget.holiday &&
        !(_closing.compareTo(_opening) > 0 || _closing == '00:00')) {
      setState(() => _error = 'Closing time must be after opening time.');
      return;
    }
    Navigator.of(context).pop(entry);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(Formatters.date(widget.day)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.holiday) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(true),
                    child: Text('Opens ${Formatters.clock12(_opening)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(false),
                    child: Text('Closes ${Formatters.clock12(_closing)}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _note,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: widget.holiday
                  ? 'Reason (optional)'
                  : 'Note (optional)',
              hintText: widget.holiday ? 'e.g. Pongal' : 'e.g. Temple festival',
            ),
          ),
          if (_error != null)
            Text(
              _error!,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
