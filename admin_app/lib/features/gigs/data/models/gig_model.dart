import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

/// `Shift` in docs/api-db/README.md section 2.7: one bookable rider gig.
class GigModel extends Equatable {
  final String id;

  /// Karaikal wall-clock, as the server stores it. No time zone conversion.
  final DateTime startsAt;
  final DateTime endsAt;
  final double rateMin;
  final double rateMax;
  final bool isPeak;
  final int capacity;
  final int bookedCount;

  const GigModel({
    required this.id,
    required this.startsAt,
    required this.endsAt,
    required this.rateMin,
    required this.rateMax,
    required this.isPeak,
    required this.capacity,
    required this.bookedCount,
  });

  factory GigModel.fromJson(Map<String, dynamic> json) => GigModel(
    id: json['id'] as String,
    startsAt: DateTime.parse('${json['date']}T${json['start_time']}'),
    endsAt: DateTime.parse('${json['date']}T${json['end_time']}'),
    rateMin: _parseDecimal(json['rate_min_per_hour']),
    rateMax: _parseDecimal(json['rate_max_per_hour']),
    isPeak: json['is_peak'] as bool? ?? false,
    capacity: json['capacity'] as int,
    bookedCount: json['booked_count'] as int? ?? 0,
  );

  @override
  List<Object?> get props => [
    id,
    startsAt,
    endsAt,
    rateMin,
    rateMax,
    isPeak,
    capacity,
    bookedCount,
  ];
}
