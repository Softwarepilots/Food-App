import 'package:intl/intl.dart';
import '../constants/app_constants.dart';

class Formatters {
  Formatters._();

  static final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: AppConstants.currencySymbol,
    decimalDigits: 2,
  );

  static String currency(num amount) => _currencyFormat.format(amount);

  /// "₹299" for whole amounts, "₹299.50" otherwise: offer headlines and thresholds, where
  /// ".00" is noise.
  static String currencyShort(num amount) => amount == amount.roundToDouble()
      ? NumberFormat.currency(
          locale: 'en_IN',
          symbol: AppConstants.currencySymbol,
          decimalDigits: 0,
        ).format(amount)
      : currency(amount);

  static String date(DateTime dateTime) => DateFormat('d MMM yyyy').format(dateTime.toLocal());

  static String time(DateTime dateTime) => DateFormat('h:mm a').format(dateTime.toLocal());

  /// "19:00" → "07:00 PM" (Business Hours slots). "00:00" reads "12:00 AM" (midnight).
  static String clock12(String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = parts.length > 1 ? parts[1].padLeft(2, '0') : '00';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '${h12.toString().padLeft(2, '0')}:$m ${h < 12 ? 'AM' : 'PM'}';
  }

  static String dateTime(DateTime dateTime) => DateFormat('d MMM yyyy, h:mm a').format(dateTime.toLocal());

  static String relative(DateTime dateTime) {
    final now = DateTime.now();
    final local = dateTime.toLocal();
    final diff = now.difference(local);

    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return date(local);
  }

  static String distanceKm(double km) {
    if (km < 1) return '${(km * 1000).round()} m';
    return '${km.toStringAsFixed(1)} km';
  }
}
