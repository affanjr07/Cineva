import 'package:cineva_flutter/screens/auth/auth_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthValidators', () {
    test('validates email addresses', () {
      expect(AuthValidators.email(''), 'Email wajib diisi.');
      expect(AuthValidators.email('not-an-email'), 'Masukkan email yang valid.');
      expect(AuthValidators.email('user@example.com'), isNull);
    });

    test('requires a password', () {
      expect(AuthValidators.password(''), 'Kata sandi wajib diisi.');
      expect(AuthValidators.password('secret'), isNull);
    });

    test('requires at least eight characters for new passwords', () {
      expect(AuthValidators.newPassword('short'), 'Gunakan minimal 8 karakter.');
      expect(AuthValidators.newPassword('long-enough'), isNull);
    });

    test('checks password confirmation', () {
      expect(
        AuthValidators.confirmPassword('other', 'secret123'),
        'Kata sandi tidak cocok.',
      );
      expect(AuthValidators.confirmPassword('secret123', 'secret123'), isNull);
    });

    test('requires a full name', () {
      expect(AuthValidators.fullName(' '), 'Nama lengkap wajib diisi.');
      expect(AuthValidators.fullName('A'), 'Masukkan nama lengkap kamu.');
      expect(AuthValidators.fullName('Affan'), isNull);
    });
  });
}
