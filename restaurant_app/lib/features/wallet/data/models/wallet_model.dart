import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

DateTime? _parseDate(dynamic value) =>
    value is String ? DateTime.tryParse(value) : null;

/// One wallet entry (#111 `recent`, #112 `entries`). Entries are append-only on the
/// server: a mistake is fixed with an `adjustment`, never by changing an old line.
/// Positive amounts are owed to the restaurant; negative ones reduce what Garuda owes.
class WalletEntryModel extends Equatable {
  /// `wallet_entry_kind`. Restaurants only see `earning`, `adjustment` and `payout`.
  static const String earning = 'earning';
  static const String adjustment = 'adjustment';
  static const String payout = 'payout';

  final int id;
  final String kind;
  final double amount;
  final String? orderId;
  final String? orderNumber;
  final String? note;
  final DateTime? createdAt;

  const WalletEntryModel({
    required this.id,
    required this.kind,
    required this.amount,
    this.orderId,
    this.orderNumber,
    this.note,
    this.createdAt,
  });

  factory WalletEntryModel.fromJson(Map<String, dynamic> json) {
    final note = (json['note'] as String?)?.trim() ?? '';
    return WalletEntryModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      kind: json['kind'] as String? ?? '',
      amount: _parseDecimal(json['amount']),
      orderId: json['order_id'] as String?,
      orderNumber: json['order_number'] as String?,
      note: note.isEmpty ? null : note,
      createdAt: _parseDate(json['created_at']),
    );
  }

  /// The row's label: "Order #GRD-12", "Paid to you · UTR123" or "Adjustment · Refund".
  /// For a payout the note carries the transfer reference when the server sends one.
  String get title {
    switch (kind) {
      case earning:
        final number = orderNumber;
        return number == null || number.isEmpty ? 'Order' : 'Order #$number';
      case payout:
        return note == null ? 'Paid to you' : 'Paid to you · $note';
      case adjustment:
        return note == null ? 'Adjustment' : 'Adjustment · $note';
      default:
        return note ?? 'Wallet entry';
    }
  }

  @override
  List<Object?> get props => [
    id,
    kind,
    amount,
    orderId,
    orderNumber,
    note,
    createdAt,
  ];
}

/// A weekly payout statement (#111 `statements`, #112): what Garuda owed the restaurant
/// for one Monday–Sunday week. Created every Monday; marked paid (with the UPI/bank
/// reference) once Garuda has transferred it.
class PayoutStatementModel extends Equatable {
  final String id;

  /// The Sunday the statement's week ended on (a date, no time).
  final DateTime? weekEnding;
  final double amount;
  final DateTime? paidAt;
  final String? reference;
  final DateTime? createdAt;

  /// The entries the statement covers; only #112 sends them, so empty in the wallet list.
  final List<WalletEntryModel> entries;

  const PayoutStatementModel({
    required this.id,
    required this.weekEnding,
    required this.amount,
    this.paidAt,
    this.reference,
    this.createdAt,
    this.entries = const [],
  });

  factory PayoutStatementModel.fromJson(Map<String, dynamic> json) {
    final reference = (json['reference'] as String?)?.trim() ?? '';
    return PayoutStatementModel(
      id: json['id'] as String? ?? '',
      weekEnding: _parseDate(json['week_ending']),
      amount: _parseDecimal(json['amount']),
      paidAt: _parseDate(json['paid_at']),
      reference: reference.isEmpty ? null : reference,
      createdAt: _parseDate(json['created_at']),
      entries: (json['entries'] as List<dynamic>? ?? const [])
          .map((e) => WalletEntryModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  bool get isPaid => paidAt != null;

  @override
  List<Object?> get props => [
    id,
    weekEnding,
    amount,
    paidAt,
    reference,
    createdAt,
    entries,
  ];
}

/// #111: the restaurant's wallet. `balance` is the sum of every entry: positive means
/// Garuda owes the restaurant, negative (after an adjustment) means the restaurant owes
/// Garuda. `appOwesYou`/`youOweApp` are the server's split of that same figure.
class WalletModel extends Equatable {
  final double balance;
  final double appOwesYou;
  final double youOweApp;

  /// Riders only (their cash-on-delivery limit); always null for restaurants.
  final double? cashLimit;

  /// The 30 newest entries, newest first.
  final List<WalletEntryModel> recent;

  /// The 12 newest weekly statements, newest first.
  final List<PayoutStatementModel> statements;

  const WalletModel({
    required this.balance,
    required this.appOwesYou,
    required this.youOweApp,
    this.cashLimit,
    this.recent = const [],
    this.statements = const [],
  });

  factory WalletModel.fromJson(Map<String, dynamic> json) => WalletModel(
    balance: _parseDecimal(json['balance']),
    appOwesYou: _parseDecimal(json['app_owes_you']),
    youOweApp: _parseDecimal(json['you_owe_app']),
    cashLimit: json['cash_limit'] == null
        ? null
        : _parseDecimal(json['cash_limit']),
    recent: (json['recent'] as List<dynamic>? ?? const [])
        .map((e) => WalletEntryModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    statements: (json['statements'] as List<dynamic>? ?? const [])
        .map((e) => PayoutStatementModel.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  /// True when adjustments have left the restaurant owing Garuda.
  bool get owesGaruda => balance < 0;

  @override
  List<Object?> get props => [
    balance,
    appOwesYou,
    youOweApp,
    cashLimit,
    recent,
    statements,
  ];
}
