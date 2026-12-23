import 'package:intl/intl.dart';

/// Pure display rules for the Earnings screen, kept out of the widgets so they can be
/// unit-tested without pumping a screen.
class EarningsDisplay {
  EarningsDisplay._();

  /// "Mon".."Sun" under each trend bar. The server sends calendar dates, so the label
  /// comes from the date itself (not the device's "today"), which keeps it right when the
  /// phone's clock or time zone differs from the server's.
  static String weekdayLabel(DateTime date) => DateFormat('EEE').format(date);

  /// "12%" next to the total, or null to hide it: the server sends null when the previous
  /// period earned nothing, where a percentage would be meaningless.
  static String? changeLabel(double? changePercent) {
    if (changePercent == null) return null;
    final value = changePercent.abs();
    final text = value >= 10 || value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1);
    return '$text%';
  }

  /// A drop is shown red with a down arrow; zero or growth is green with an up arrow.
  static bool isDrop(double? changePercent) => (changePercent ?? 0) < 0;

  /// Each bar's height as a 0..1 share of the best day. All-zero weeks give all zeros,
  /// instead of dividing by zero.
  static List<double> barFractions(List<double> amounts) {
    final max = amounts.fold<double>(0, (m, a) => a > m ? a : m);
    if (max <= 0) return [for (final _ in amounts) 0];
    return [for (final a in amounts) (a / max).clamp(0, 1).toDouble()];
  }
}
