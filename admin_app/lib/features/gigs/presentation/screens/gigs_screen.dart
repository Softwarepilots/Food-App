import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../providers/gig_admin_provider.dart';

class GigsScreen extends ConsumerStatefulWidget {
  const GigsScreen({super.key});

  @override
  ConsumerState<GigsScreen> createState() => _GigsScreenState();
}

class _GigsScreenState extends ConsumerState<GigsScreen> {
  Future<void> _openForm() async {
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => const _GigFormDialog(),
    );
    if (body == null) return;
    try {
      await ref.read(gigAdminProvider.notifier).create(body);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(gigAdminProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gigs'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(gigAdminProvider.notifier).refresh(),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: _openForm,
            icon: const Icon(Icons.add),
            label: const Text('Create gig'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        child: _buildBody(state),
      ),
    );
  }

  Widget _buildBody(GigAdminState state) {
    if (state.isLoading && state.gigs.isEmpty) {
      return const LoadingIndicator();
    }
    if (state.failure != null && state.gigs.isEmpty) {
      return ErrorView(
        failure: state.failure!,
        onRetry: () => ref.read(gigAdminProvider.notifier).refresh(),
      );
    }
    if (state.gigs.isEmpty) {
      return const EmptyView(
        title: 'No upcoming gigs',
        message: 'Create a gig so riders can book it.',
        icon: Icons.event_available_outlined,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('Date')),
          DataColumn(label: Text('Time')),
          DataColumn(label: Text('Rate per hour')),
          DataColumn(label: Text('Booked')),
          DataColumn(label: Text('Peak')),
        ],
        rows: [
          for (final gig in state.gigs)
            DataRow(
              cells: [
                DataCell(Text(Formatters.date(gig.startsAt))),
                DataCell(
                  Text(
                    '${Formatters.time(gig.startsAt)} – ${Formatters.time(gig.endsAt)}',
                  ),
                ),
                DataCell(
                  Text(
                    '${Formatters.currency(gig.rateMin)} – ${Formatters.currency(gig.rateMax)}',
                  ),
                ),
                DataCell(
                  Text(
                    '${gig.bookedCount}/${gig.capacity}',
                    style: AppTextStyles.bodyMedium,
                  ),
                ),
                DataCell(Text(gig.isPeak ? 'Yes' : 'No')),
              ],
            ),
        ],
      ),
    );
  }
}

class _GigFormDialog extends StatefulWidget {
  const _GigFormDialog();

  @override
  State<_GigFormDialog> createState() => _GigFormDialogState();
}

class _GigFormDialogState extends State<_GigFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _rateMin = TextEditingController();
  final _rateMax = TextEditingController();
  final _capacity = TextEditingController();
  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;
  bool _isPeak = false;
  String? _whenError;

  @override
  void dispose() {
    _rateMin.dispose();
    _rateMax.dispose();
    _capacity.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateUtils.dateOnly(now),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          (isStart ? _start : _end) ?? const TimeOfDay(hour: 11, minute: 0),
    );
    if (picked == null) return;
    setState(() => isStart ? _start = picked : _end = picked);
  }

  static int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static String? _rate(String? value) {
    final rate = double.tryParse(value ?? '');
    return rate == null || rate < 0 ? 'Enter an amount' : null;
  }

  void _submit() {
    final date = _date, start = _start, end = _end;
    setState(() {
      _whenError = date == null || start == null || end == null
          ? 'Pick a date, start time and end time'
          : _minutes(end) <= _minutes(start)
          ? 'End time must be after start time'
          : null;
    });
    if (!_formKey.currentState!.validate() || _whenError != null) return;
    Navigator.of(context).pop(<String, dynamic>{
      'date':
          '${date!.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      'start_time': _hhmm(start!),
      'end_time': _hhmm(end!),
      'rate_min_per_hour': double.parse(_rateMin.text),
      'rate_max_per_hour': double.parse(_rateMax.text),
      'capacity': int.parse(_capacity.text),
      'is_peak': _isPeak,
    });
  }

  @override
  Widget build(BuildContext context) {
    const decimal = TextInputType.numberWithOptions(decimal: true);
    return AlertDialog(
      title: const Text('Create gig'),
      content: Form(
        key: _formKey,
        child: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton(
                  onPressed: _pickDate,
                  child: Text(
                    _date == null ? 'Pick date' : Formatters.date(_date!),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(isStart: true),
                        child: Text(
                          _start == null
                              ? 'Start time'
                              : _start!.format(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickTime(isStart: false),
                        child: Text(
                          _end == null ? 'End time' : _end!.format(context),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_whenError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _whenError!,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rateMin,
                  keyboardType: decimal,
                  decoration: const InputDecoration(
                    labelText: 'Minimum rate per hour (₹)',
                  ),
                  validator: _rate,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rateMax,
                  keyboardType: decimal,
                  decoration: const InputDecoration(
                    labelText: 'Maximum rate per hour (₹)',
                  ),
                  validator: (v) {
                    final error = _rate(v);
                    if (error != null) return error;
                    final min = double.tryParse(_rateMin.text) ?? 0;
                    return double.parse(v!) < min
                        ? 'Can\'t be lower than the minimum'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _capacity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Riders needed'),
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    return n == null || n < 1 || n > 1000
                        ? 'Enter 1 to 1000'
                        : null;
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Peak hours'),
                  value: _isPeak,
                  onChanged: (v) => setState(() => _isPeak = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Create')),
      ],
    );
  }
}
