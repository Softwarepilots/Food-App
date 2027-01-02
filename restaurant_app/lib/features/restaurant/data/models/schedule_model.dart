import 'package:equatable/equatable.dart';

/// "HH:MM:SS" (or "HH:MM") from the API → "HH:MM".
String _hhmm(Object? value) {
  final s = value as String? ?? '00:00';
  return s.length >= 5 ? s.substring(0, 5) : s;
}

/// One meal slot (#128/#129): 0 Breakfast, 1 Lunch, 2 Evening, 3 Dinner. The same times every
/// open day. A closing time of "00:00" means midnight.
class HourSlotModel extends Equatable {
  final int slot;
  final String name;
  final String openingTime; // "HH:MM"
  final String closingTime; // "HH:MM"
  final bool isEnabled;

  const HourSlotModel({
    required this.slot,
    required this.name,
    required this.openingTime,
    required this.closingTime,
    required this.isEnabled,
  });

  factory HourSlotModel.fromJson(Map<String, dynamic> json) => HourSlotModel(
    slot: json['slot'] as int,
    name: json['name'] as String? ?? '',
    openingTime: _hhmm(json['opening_time']),
    closingTime: _hhmm(json['closing_time']),
    isEnabled: json['is_enabled'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {
    'slot': slot,
    'opening_time': '$openingTime:00',
    'closing_time': '$closingTime:00',
    'is_enabled': isEnabled,
  };

  HourSlotModel copyWith({
    String? openingTime,
    String? closingTime,
    bool? isEnabled,
  }) => HourSlotModel(
    slot: slot,
    name: name,
    openingTime: openingTime ?? this.openingTime,
    closingTime: closingTime ?? this.closingTime,
    isEnabled: isEnabled ?? this.isEnabled,
  );

  /// Mirrors the server rule: closing after opening, or 00:00 (midnight).
  bool get isValidSpan =>
      closingTime.compareTo(openingTime) > 0 ||
      (closingTime == '00:00' && openingTime != '00:00');

  @override
  List<Object?> get props => [slot, name, openingTime, closingTime, isEnabled];
}

/// #128: the open weekdays (0 = Monday) and the 4 slots. [usesSlots] false = the restaurant
/// still runs on older per-day hours; [slots] are then suggested defaults.
class ScheduleModel extends Equatable {
  final bool usesSlots;
  final Set<int> openDays;
  final List<HourSlotModel> slots;

  const ScheduleModel({
    required this.usesSlots,
    required this.openDays,
    required this.slots,
  });

  factory ScheduleModel.fromJson(Map<String, dynamic> json) => ScheduleModel(
    usesSlots: json['uses_slots'] as bool? ?? false,
    openDays: {
      for (final d in json['open_days'] as List<dynamic>? ?? const []) d as int,
    },
    slots: [
      for (final s in json['slots'] as List<dynamic>? ?? const [])
        HourSlotModel.fromJson(s as Map<String, dynamic>),
    ],
  );

  Map<String, dynamic> toJson() => {
    'open_days': openDays.toList()..sort(),
    'slots': [for (final s in slots) s.toJson()],
  };

  ScheduleModel copyWith({Set<int>? openDays, List<HourSlotModel>? slots}) =>
      ScheduleModel(
        usesSlots: usesSlots,
        openDays: openDays ?? this.openDays,
        slots: slots ?? this.slots,
      );

  @override
  List<Object?> get props => [usesSlots, openDays, slots];
}

/// #130/#131: one date closed (Holiday Schedule) or open at other hours (Special Timings).
class SpecialDayModel extends Equatable {
  final DateTime day; // local calendar date
  final bool isClosed;
  final String? openingTime; // "HH:MM" when open
  final String? closingTime;
  final String? note;

  const SpecialDayModel({
    required this.day,
    required this.isClosed,
    this.openingTime,
    this.closingTime,
    this.note,
  });

  factory SpecialDayModel.fromJson(Map<String, dynamic> json) =>
      SpecialDayModel(
        day: DateTime.parse(json['day'] as String),
        isClosed: json['is_closed'] as bool? ?? true,
        openingTime: json['opening_time'] == null
            ? null
            : _hhmm(json['opening_time']),
        closingTime: json['closing_time'] == null
            ? null
            : _hhmm(json['closing_time']),
        note: json['note'] as String?,
      );

  /// "2027-01-14", the path segment of #131/#132.
  static String dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'is_closed': isClosed,
    if (!isClosed) 'opening_time': '$openingTime:00',
    if (!isClosed) 'closing_time': '$closingTime:00',
    'note': (note == null || note!.trim().isEmpty) ? null : note!.trim(),
  };

  @override
  List<Object?> get props => [day, isClosed, openingTime, closingTime, note];
}
