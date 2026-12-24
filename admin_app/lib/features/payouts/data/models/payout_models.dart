import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

String? _string(dynamic value) {
  final s = value?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

DateTime? _date(dynamic value) =>
    value == null ? null : DateTime.tryParse(value.toString());

/// The two kinds of wallet owner. The API sends and filters by these exact strings.
enum WalletParty {
  restaurant('restaurant', 'Restaurants', 'Restaurant'),
  rider('rider', 'Riders', 'Rider');

  const WalletParty(this.apiValue, this.pluralLabel, this.label);

  final String apiValue;
  final String pluralLabel;
  final String label;

  static WalletParty fromApi(dynamic value) =>
      value == 'rider' ? WalletParty.rider : WalletParty.restaurant;
}

/// The admin-made wallet entries #114 accepts. Order earnings and payouts are written by the
/// server only.
enum WalletEntryKind {
  cashDeposit('cash_deposit'),
  adjustment('adjustment');

  const WalletEntryKind(this.apiValue);

  final String apiValue;
}

/// #113 `bank`: only the last 4 digits; the full number is on the statement (#115) when paying.
class WalletBankModel extends Equatable {
  final String accountHolderName;
  final String accountLast4;
  final String ifscCode;
  final String bankName;

  const WalletBankModel({
    required this.accountHolderName,
    required this.accountLast4,
    required this.ifscCode,
    required this.bankName,
  });

  factory WalletBankModel.fromJson(Map<String, dynamic> json) =>
      WalletBankModel(
        accountHolderName: json['account_holder_name']?.toString() ?? '',
        accountLast4: json['account_last4']?.toString() ?? '',
        ifscCode: json['ifsc_code']?.toString() ?? '',
        bankName: json['bank_name']?.toString() ?? '',
      );

  @override
  List<Object?> get props => [
    accountHolderName,
    accountLast4,
    ifscCode,
    bankName,
  ];
}

/// One #113 row: a restaurant's or rider's running balance.
/// Positive = Garuda owes them; negative = they owe Garuda (e.g. a rider's collected cash).
class WalletBalanceModel extends Equatable {
  final WalletParty party;
  final String partyId;
  final String name;
  final String? phone;
  final double balance;
  final String? upiId;
  final WalletBankModel? bank;

  const WalletBalanceModel({
    required this.party,
    required this.partyId,
    required this.name,
    this.phone,
    required this.balance,
    this.upiId,
    this.bank,
  });

  factory WalletBalanceModel.fromJson(Map<String, dynamic> json) =>
      WalletBalanceModel(
        party: WalletParty.fromApi(json['party']),
        partyId: json['party_id'].toString(),
        name: json['name']?.toString() ?? '',
        phone: _string(json['phone']),
        balance: _parseDecimal(json['balance']),
        upiId: _string(json['upi_id']),
        bank: json['bank'] is Map<String, dynamic>
            ? WalletBankModel.fromJson(json['bank'] as Map<String, dynamic>)
            : null,
      );

  @override
  List<Object?> get props => [
    party,
    partyId,
    name,
    phone,
    balance,
    upiId,
    bank,
  ];
}

/// #114's response: one wallet entry.
class WalletEntryModel extends Equatable {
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

  factory WalletEntryModel.fromJson(Map<String, dynamic> json) =>
      WalletEntryModel(
        id: json['id'] is int
            ? json['id'] as int
            : int.tryParse(json['id'].toString()) ?? 0,
        kind: json['kind']?.toString() ?? '',
        amount: _parseDecimal(json['amount']),
        orderId: _string(json['order_id']),
        orderNumber: _string(json['order_number']),
        note: _string(json['note']),
        createdAt: _date(json['created_at']),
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

/// #115 `payout_to`: where to send the money. The account number is the FULL number (admin only).
class PayoutToModel extends Equatable {
  final String? upiId;
  final String? accountHolderName;
  final String? accountNumber;
  final String? ifscCode;
  final String? bankName;

  const PayoutToModel({
    this.upiId,
    this.accountHolderName,
    this.accountNumber,
    this.ifscCode,
    this.bankName,
  });

  factory PayoutToModel.fromJson(Map<String, dynamic> json) => PayoutToModel(
    upiId: _string(json['upi_id']),
    accountHolderName: _string(json['account_holder_name']),
    accountNumber: _string(json['account_number']),
    ifscCode: _string(json['ifsc_code']),
    bankName: _string(json['bank_name']),
  );

  bool get hasBank => accountNumber != null;

  @override
  List<Object?> get props => [
    upiId,
    accountHolderName,
    accountNumber,
    ifscCode,
    bankName,
  ];
}

/// One weekly payout statement (#115 row, also returned by #116 and #117).
class PayoutStatementModel extends Equatable {
  final String id;
  final WalletParty party;
  final String partyId;
  final String name;

  /// The Sunday the statement's week ended on (a date, no time).
  final DateTime weekEnding;
  final double amount;
  final DateTime? paidAt;
  final String? reference;
  final DateTime? createdAt;
  final PayoutToModel? payoutTo;

  const PayoutStatementModel({
    required this.id,
    required this.party,
    required this.partyId,
    required this.name,
    required this.weekEnding,
    required this.amount,
    this.paidAt,
    this.reference,
    this.createdAt,
    this.payoutTo,
  });

  factory PayoutStatementModel.fromJson(Map<String, dynamic> json) =>
      PayoutStatementModel(
        id: json['id'].toString(),
        party: WalletParty.fromApi(json['party']),
        partyId: json['party_id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        weekEnding: _date(json['week_ending']) ?? DateTime(1970),
        amount: _parseDecimal(json['amount']),
        paidAt: _date(json['paid_at']),
        reference: _string(json['reference']),
        createdAt: _date(json['created_at']),
        payoutTo: json['payout_to'] is Map<String, dynamic>
            ? PayoutToModel.fromJson(json['payout_to'] as Map<String, dynamic>)
            : null,
      );

  bool get isPaid => paidAt != null;

  @override
  List<Object?> get props => [
    id,
    party,
    partyId,
    name,
    weekEnding,
    amount,
    paidAt,
    reference,
    createdAt,
    payoutTo,
  ];
}

/// #118's file: the CSV bytes and the name the server suggested.
class StatementsCsv {
  final String fileName;
  final List<int> bytes;

  const StatementsCsv({required this.fileName, required this.bytes});
}

/// Mirrors #114's server checks so the admin sees mistakes before sending. Keys are the API's
/// field names, so client and server errors render the same way.
Map<String, List<String>> validateWalletEntry({
  required WalletEntryKind kind,
  required double? amount,
  required String note,
}) {
  final errors = <String, List<String>>{};
  if (amount == null) {
    errors['amount'] = ['Enter an amount.'];
  } else if (kind == WalletEntryKind.cashDeposit && amount <= 0) {
    errors['amount'] = ['The deposit must be more than ₹0.'];
  } else if (amount == 0) {
    errors['amount'] = ['The adjustment can\'t be ₹0.'];
  }
  if (kind == WalletEntryKind.adjustment && note.trim().isEmpty) {
    errors['note'] = ['Say why (e.g. refund, penalty, bonus).'];
  }
  return errors;
}

/// #117's reference rule: the UPI/bank transaction reference, 3–60 characters.
String? validatePaymentReference(String reference) {
  final r = reference.trim();
  if (r.length < 3 || r.length > 60) return 'Enter 3 to 60 characters.';
  return null;
}
