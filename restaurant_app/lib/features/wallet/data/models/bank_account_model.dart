import 'package:equatable/equatable.dart';

/// #103 / #104: the restaurant's payout bank account. The server never sends the full
/// account number back, only its last four digits, so the app can only show it masked.
class BankAccountModel extends Equatable {
  final String accountHolderName;
  final String accountLast4;
  final String ifscCode;
  final String? bankName;
  final DateTime? updatedAt;

  const BankAccountModel({
    required this.accountHolderName,
    required this.accountLast4,
    required this.ifscCode,
    this.bankName,
    this.updatedAt,
  });

  factory BankAccountModel.fromJson(Map<String, dynamic> json) {
    final bank = (json['bank_name'] as String?)?.trim() ?? '';
    return BankAccountModel(
      accountHolderName: json['account_holder_name'] as String? ?? '',
      accountLast4: json['account_last4'] as String? ?? '',
      ifscCode: json['ifsc_code'] as String? ?? '',
      bankName: bank.isEmpty ? null : bank,
      updatedAt: json['updated_at'] == null
          ? null
          : DateTime.tryParse(json['updated_at'] as String),
    );
  }

  /// "XXXX XXXX 1234": enough for the owner to recognise the account.
  String get maskedNumber => 'XXXX XXXX $accountLast4';

  @override
  List<Object?> get props => [
    accountHolderName,
    accountLast4,
    ifscCode,
    bankName,
    updatedAt,
  ];
}

/// The #104 PUT body. Built from the form; the number is sent once and never stored.
class BankAccountInput extends Equatable {
  final String accountHolderName;
  final String accountNumber;
  final String ifscCode;
  final String? bankName;

  const BankAccountInput({
    required this.accountHolderName,
    required this.accountNumber,
    required this.ifscCode,
    this.bankName,
  });

  /// Trims and upper-cases the IFSC so the server's pattern check matches what was typed.
  Map<String, dynamic> toJson() {
    final bank = bankName?.trim() ?? '';
    return {
      'account_holder_name': accountHolderName.trim(),
      'account_number': accountNumber.trim(),
      'ifsc_code': ifscCode.trim().toUpperCase(),
      if (bank.isNotEmpty) 'bank_name': bank,
    };
  }

  @override
  List<Object?> get props => [
    accountHolderName,
    accountNumber,
    ifscCode,
    bankName,
  ];
}
