import 'package:intl/intl.dart';

import '../../data/datasources/analytics_remote_datasource.dart';

/// Pure label rules for the Analytics chart, kept out of the widgets so they can be
/// unit-tested. Dates come from the server's calendar dates, never the phone's clock.
class AnalyticsDisplay {
  AnalyticsDisplay._();

  /// Every how many bars an axis label fits: 7 daily bars all get one; 30 daily and 13
  /// weekly bars are too narrow, so only some are labelled.
  static int labelEvery(AnalyticsRange range) {
    switch (range) {
      case AnalyticsRange.week:
        return 1;
      case AnalyticsRange.month:
        return 6;
      case AnalyticsRange.quarter:
        return 3;
    }
  }

  /// The label under bar [index] of [count], or '' for an unlabelled bar. Counted from the
  /// newest bar, so the latest day/week is always labelled.
  static String axisLabel(
    AnalyticsRange range,
    DateTime date,
    int index,
    int count,
  ) {
    if ((count - 1 - index) % labelEvery(range) != 0) return '';
    switch (range) {
      case AnalyticsRange.week:
        return DateFormat('EEE').format(date);
      case AnalyticsRange.month:
        return DateFormat('d/M').format(date);
      case AnalyticsRange.quarter:
        return DateFormat('d MMM').format(date);
    }
  }

  /// What a long-press on a bar says about its day or week.
  static String barTitle(AnalyticsRange range, DateTime date) =>
      range == AnalyticsRange.quarter
      ? 'Week of ${DateFormat('d MMM').format(date)}'
      : DateFormat('EEE, d MMM').format(date);
}
