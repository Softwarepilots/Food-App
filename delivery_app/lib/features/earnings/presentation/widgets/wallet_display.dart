import '../../../../core/utils/formatters.dart';
import '../../data/models/wallet_model.dart';

/// Pure display rules for the Wallet and Statement screens, kept out of the widgets so
/// they can be unit-tested without pumping a screen.
class WalletDisplay {
  WalletDisplay._();

  /// "Garuda owes you ₹X", "You owe Garuda ₹X" or "You're all settled".
  static String balanceHeadline(double balance) {
    if (balance > 0) return 'Garuda owes you ${Formatters.currency(balance)}';
    if (balance < 0) return 'You owe Garuda ${Formatters.currency(-balance)}';
    return "You're all settled";
  }

  /// A Pilot only owes Garuda the cash they collected on COD orders (or an adjustment),
  /// so a negative balance is explained in those words.
  static String? balanceExplainer(double balance) =>
      balance < 0 ? 'Cash you collected on cash orders' : null;

  /// Share of the cash limit the Pilot is holding, 0..1, or null when there's no bar to
  /// show (nothing held, or no limit).
  static double? cashLimitFraction(WalletModel wallet) {
    final limit = wallet.cashLimit;
    if (wallet.cashHeld <= 0 || limit == null || limit <= 0) return null;
    return (wallet.cashHeld / limit).clamp(0, 1).toDouble();
  }

  /// True once #41 will refuse cash orders (the server's rule: held >= limit).
  static bool atCashLimit(WalletModel wallet) {
    final limit = wallet.cashLimit;
    return limit != null && wallet.cashHeld > 0 && wallet.cashHeld >= limit;
  }

  /// One line per entry, e.g. "Order #GRD-12 · Trip pay" or "Adjustment · Fuel bonus".
  static String entryTitle(WalletEntryModel entry) {
    final order = _order(entry.orderNumber);
    final note = _clean(entry.note);
    switch (entry.kind) {
      case WalletEntryKind.riderEarning:
        return order == null ? 'Trip pay' : '$order · Trip pay';
      case WalletEntryKind.cashCollected:
        return order == null ? 'Cash collected' : 'Cash collected · $order';
      case WalletEntryKind.cashDeposit:
        return 'Cash deposited';
      case WalletEntryKind.payout:
        return note == null ? 'Paid to you' : 'Paid to you · $note';
      case WalletEntryKind.adjustment:
        return note == null ? 'Adjustment' : 'Adjustment · $note';
      case WalletEntryKind.unknown:
        return note ?? order ?? 'Wallet entry';
    }
  }

  /// "+₹45.00" or "−₹350.00" (a real minus sign, as on a bank statement).
  static String signedAmount(double amount) {
    final text = Formatters.currency(amount.abs());
    return amount < 0 ? '−$text' : '+$text';
  }

  /// "Week ending 20 Dec 2026".
  static String weekEnding(PayoutStatementModel statement) =>
      'Week ending ${Formatters.date(statement.weekEnding)}';

  /// "Paid on 22 Dec 2026 · UTR123" or "Unpaid".
  static String statementStatus(PayoutStatementModel statement) {
    final paidAt = statement.paidAt;
    if (paidAt == null) return 'Unpaid';
    final ref = _clean(statement.reference);
    final paid = 'Paid on ${Formatters.date(paidAt)}';
    return ref == null ? paid : '$paid · $ref';
  }

  static String? _order(String? orderNumber) {
    final number = _clean(orderNumber);
    return number == null ? null : 'Order #$number';
  }

  static String? _clean(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}
