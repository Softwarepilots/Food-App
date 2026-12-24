class Validators {
  Validators._();

  static final RegExp _phoneRegex = RegExp(r'^\+?[1-9]\d{7,14}$');

  static String? phone(String? value) {
    if (value == null || value.trim().isEmpty) return 'Phone number is required';
    if (!_phoneRegex.hasMatch(value.trim())) return 'Enter a valid phone number, e.g. +919876543210';
    return null;
  }

  /// A 10-digit Indian mobile number typed without the country code (the field shows a fixed
  /// +91). Indian mobiles start with 6, 7, 8 or 9.
  static String? indianMobile(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Mobile number is required';
    if (!RegExp(r'^\d{10}$').hasMatch(v)) return 'Enter your 10-digit mobile number';
    if (!RegExp(r'^[6-9]').hasMatch(v)) return 'Enter a valid mobile number';
    return null;
  }

  static String? otp(String? value, {int length = 6}) {
    if (value == null || value.trim().isEmpty) return 'Enter the OTP';
    if (value.trim().length != length || !RegExp(r'^\d+$').hasMatch(value.trim())) {
      return 'Enter the $length-digit OTP';
    }
    return null;
  }

  static String? required(String? value, {String fieldName = 'This field'}) {
    if (value == null || value.trim().isEmpty) return '$fieldName is required';
    return null;
  }

  static String? pincode(String? value) {
    if (value == null || value.trim().isEmpty) return 'Pincode is required';
    if (!RegExp(r'^\d{4,10}$').hasMatch(value.trim())) return 'Enter a valid pincode';
    return null;
  }

  static final RegExp _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required';
    if (!_emailRegex.hasMatch(value.trim())) return 'Enter a valid email, e.g. name@example.com';
    return null;
  }

  /// A new password (Register, Reset): same 8-128 rule as the server (`Password` in auth/schemas.py).
  static String? newPassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    if (value.length < 8) return 'Password must be at least 8 characters';
    if (value.length > 128) return 'Password must be at most 128 characters';
    if (value.trim().isEmpty) return "Password can't be only spaces";
    return null;
  }

  /// Login only checks presence: older accounts may predate the length rule.
  static String? loginPassword(String? value) =>
      (value == null || value.isEmpty) ? 'Password is required' : null;

  static String? confirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Please re-enter the password';
    if (value != password) return "Passwords don't match";
    return null;
  }

  /// Full name: matches the server's 1-100 characters, and needs at least one letter.
  static String? fullName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Full name is required';
    if (v.length > 100) return 'Name must be at most 100 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(v)) return 'Enter a valid name';
    return null;
  }

  static String? resetCode(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter the code from your email';
    if (!RegExp(r'^\d{6}$').hasMatch(v)) return 'Enter the 6-digit code';
    return null;
  }

  /// Payout bank account (#104): the same 9-18 digit rule as the server.
  static String? bankAccountNumber(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Account number is required';
    if (!RegExp(r'^\d{9,18}$').hasMatch(v)) return 'Enter 9 to 18 digits';
    return null;
  }

  /// Nothing else catches a mistyped account number before payouts go to it.
  static String? confirmBankAccountNumber(String? value, String accountNumber) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Re-enter the account number';
    if (v != accountNumber.trim()) return "The account numbers don't match";
    return null;
  }

  /// IFSC: 4 letters, a 0, then 6 letters or digits (e.g. SBIN0001234), as the server checks.
  static String? ifsc(String? value) {
    final v = value?.trim().toUpperCase() ?? '';
    if (v.isEmpty) return 'IFSC code is required';
    if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(v)) return 'For example: SBIN0001234';
    return null;
  }

  /// Optional payout UPI ID (#119): empty is fine (no UPI); otherwise the server's
  /// `name@bank` pattern.
  static String? upiId(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return null;
    if (!RegExp(r'^[A-Za-z0-9._-]{2,256}@[A-Za-z][A-Za-z0-9]{1,63}$').hasMatch(v)) {
      return 'For example: name@okaxis';
    }
    return null;
  }
}
