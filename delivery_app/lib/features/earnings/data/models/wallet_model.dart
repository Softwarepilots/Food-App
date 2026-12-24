import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

DateTime _parseDate(dynamic value) =>
    DateTime.tryParse(value?.toString() ?? '') ?? DateTime.now();

DateTime? _parseOptionalDate(dynamic value) =>
    value == null ? null : DateTime.tryParse(value.toString());

/// The `wallet_entry_kind` values a Pilot can see. `earning` is the restaurant's kind and
/// never reaches this app; anything new from the server falls back to [unknown].
enum WalletEntryKind {
  riderEarning('rider_earning'),
  cashCollected('cash_collected'),
  cashDeposit('cash_deposit'),
  payout('payout'),
  adjustment('adjustment'),
  unknown('');

  const WalletEntryKind(this.apiValue);
  final String apiValue;

  static WalletEntryKind fromApi(String? value) => WalletEntryKind.values
      .firstWhere((k) => k.apiValue == value, orElse: () => unknown);
}

/// One wallet line (`Entry`). Positive = Garuda owes the Pilot more; negative = less
/// (or the Pilot owes Garuda, e.g. cash collected on a COD order).
class WalletEntryModel extends Equatable {
  final String id;
  final WalletEntryKind kind;
  final double amount;
  final String? orderId;
  final String? orderNumber;

  /// Admin's note on an adjustment; on a payout, the UPI/bank reference.
  final String? note;
  final DateTime createdAt;

  const WalletEntryModel({
    required this.id,
    required this.kind,
    required this.amount,
    required this.orderId,
    required this.orderNumber,
    required this.note,
    required this.createdAt,
  });

  factory WalletEntryModel.fromJson(Map<String, dynamic> json) =>
      WalletEntryModel(
        // A bigint on the server; kept as a string so any size fits.
        id: json['id'].toString(),
        kind: WalletEntryKind.fromApi(json['kind'] as String?),
        amount: _parseDecimal(json['amount']),
        orderId: json['order_id'] as String?,
        orderNumber: json['order_number'] as String?,
        note: json['note'] as String?,
        createdAt: _parseDate(json['created_at']),
      );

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

/// A weekly payout statement (`Statement`; #112 adds its [entries]).
class PayoutStatementModel extends Equatable {
  final String id;

  /// The Sunday the statement's week ended on (a date, no time).
  final DateTime weekEnding;
  final double amount;
  final DateTime? paidAt;

  /// The UPI/bank reference the admin recorded when paying.
  final String? reference;
  final DateTime createdAt;

  /// Only #112 sends these; the wallet's statement list leaves them empty.
  final List<WalletEntryModel> entries;

  const PayoutStatementModel({
    required this.id,
    required this.weekEnding,
    required this.amount,
    required this.paidAt,
    required this.reference,
    required this.createdAt,
    this.entries = const [],
  });

  bool get isPaid => paidAt != null;

  factory PayoutStatementModel.fromJson(Map<String, dynamic> json) =>
      PayoutStatementModel(
        id: json['id'] as String,
        weekEnding: _parseDate(json['week_ending']),
        amount: _parseDecimal(json['amount']),
        paidAt: _parseOptionalDate(json['paid_at']),
        reference: json['reference'] as String?,
        createdAt: _parseDate(json['created_at']),
        entries: (json['entries'] as List<dynamic>? ?? [])
            .map((e) => WalletEntryModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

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

/// #110 `Wallet`. [balance] is the sum of every entry: positive = Garuda owes the Pilot,
/// negative = the Pilot holds Garuda's cash from COD orders.
class WalletModel extends Equatable {
  final double balance;
  final double appOwesYou;
  final double youOweApp;

  /// Cash a Pilot may hold before cash orders are refused (#41 `cash_limit`); null = no limit.
  final double? cashLimit;

  /// The 30 newest entries, newest first.
  final List<WalletEntryModel> recent;

  /// The 12 newest statements, newest first.
  final List<PayoutStatementModel> statements;

  const WalletModel({
    required this.balance,
    required this.appOwesYou,
    required this.youOweApp,
    required this.cashLimit,
    required this.recent,
    required this.statements,
  });

  /// Cash the Pilot is holding for Garuda (0 when Garuda owes them).
  double get cashHeld => balance < 0 ? -balance : 0;

  factory WalletModel.fromJson(Map<String, dynamic> json) => WalletModel(
    balance: _parseDecimal(json['balance']),
    appOwesYou: _parseDecimal(json['app_owes_you']),
    youOweApp: _parseDecimal(json['you_owe_app']),
    cashLimit: json['cash_limit'] == null
        ? null
        : _parseDecimal(json['cash_limit']),
    recent: (json['recent'] as List<dynamic>? ?? [])
        .map((e) => WalletEntryModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    statements: (json['statements'] as List<dynamic>? ?? [])
        .map((e) => PayoutStatementModel.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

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
