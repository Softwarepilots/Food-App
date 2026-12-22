import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/utils/validators.dart';

void main() {
  test('login takes the 10 digits after the fixed +91', () {
    expect(Validators.indianMobile(''), 'Mobile number is required');
    expect(
      Validators.indianMobile('98765'),
      'Enter your 10-digit mobile number',
    );
    expect(Validators.indianMobile('98765432101'), isNotNull);
    expect(Validators.indianMobile('+919876543210'), isNotNull);
    expect(
      Validators.indianMobile('5876543210'),
      'Enter a valid mobile number',
    );
    expect(Validators.indianMobile(' 9876543210 '), isNull);
  });
}
