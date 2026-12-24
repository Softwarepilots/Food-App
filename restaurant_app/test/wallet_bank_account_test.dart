import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/utils/validators.dart';
import 'package:garuda_partner/features/wallet/data/models/bank_account_model.dart';
import 'package:garuda_partner/features/wallet/data/models/payout_entry_model.dart';

void main() {
  group('BankAccountModel', () {
    test('parses #103 and only ever exposes the last four digits', () {
      final a = BankAccountModel.fromJson({
        'account_holder_name': 'Hotel Sri Murugan',
        'account_last4': '4321',
        'ifsc_code': 'SBIN0001234',
        'bank_name': 'State Bank of India',
        'updated_at': '2026-12-20T10:00:00Z',
      });

      expect(a.accountHolderName, 'Hotel Sri Murugan');
      expect(a.maskedNumber, 'XXXX XXXX 4321');
      expect(a.bankName, 'State Bank of India');
      expect(a.updatedAt, DateTime.utc(2026, 12, 20, 10));
    });

    test('a blank bank name reads as none', () {
      final a = BankAccountModel.fromJson({
        'account_holder_name': 'A',
        'account_last4': '0000',
        'ifsc_code': 'HDFC0000001',
        'bank_name': '  ',
        'updated_at': null,
      });
      expect(a.bankName, isNull);
      expect(a.updatedAt, isNull);
    });
  });

  test(
    'BankAccountInput trims, upper-cases the IFSC and drops an empty bank name',
    () {
      const input = BankAccountInput(
        accountHolderName: ' Murugan S ',
        accountNumber: '123456789012 ',
        ifscCode: 'sbin0001234',
        bankName: ' ',
      );
      expect(input.toJson(), {
        'account_holder_name': 'Murugan S',
        'account_number': '123456789012',
        'ifsc_code': 'SBIN0001234',
      });
    },
  );

  group('bank validators match the server rules', () {
    test('account number: 9 to 18 digits', () {
      expect(Validators.bankAccountNumber(''), isNotNull);
      expect(Validators.bankAccountNumber('12345678'), isNotNull);
      expect(Validators.bankAccountNumber('123456789'), isNull);
      expect(Validators.bankAccountNumber('123456789012345678'), isNull);
      expect(Validators.bankAccountNumber('1234567890123456789'), isNotNull);
      expect(Validators.bankAccountNumber('12345678a'), isNotNull);
    });

    test('confirmation must match', () {
      expect(
        Validators.confirmBankAccountNumber('123456789', '123456789'),
        isNull,
      );
      expect(
        Validators.confirmBankAccountNumber('123456780', '123456789'),
        isNotNull,
      );
      expect(Validators.confirmBankAccountNumber('', '123456789'), isNotNull);
    });

    test('IFSC: AAAA0XXXXXX, case-insensitive as typed', () {
      expect(Validators.ifsc('SBIN0001234'), isNull);
      expect(Validators.ifsc('sbin0abc123'), isNull);
      expect(Validators.ifsc('SBIN1001234'), isNotNull);
      expect(Validators.ifsc('SBI0001234'), isNotNull);
      expect(Validators.ifsc(''), isNotNull);
    });
  });

  test('PayoutEntryModel parses decimal strings', () {
    final e = PayoutEntryModel.fromJson({
      'order_id': 'o-1',
      'order_number': 'GAR10253',
      'delivered_at': '2026-12-21T08:30:00Z',
      'sales': '420.00',
      'commission': '63.00',
      'payout': '357.00',
    });
    expect(e.orderNumber, 'GAR10253');
    expect(e.sales, 420.0);
    expect(e.commission, 63.0);
    expect(e.payout, 357.0);
    expect(e.deliveredAt, DateTime.utc(2026, 12, 21, 8, 30));
  });
}
