import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/utils/age.dart';
import 'package:bhet/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validators (mirror the server rules)', () {
    test('email', () {
      expect(Validators.email(''), S.emailRequired);
      expect(Validators.email('not-an-email'), S.emailInvalid);
      expect(Validators.email('  asha@example.test '), isNull);
      expect(Validators.email('${'a' * 250}@x.io'), S.emailInvalid); // over 254
    });

    test('new password: 8+, a letter, a digit, max 72 bytes', () {
      expect(Validators.newPassword(''), S.passwordRequired);
      expect(Validators.newPassword('ab1'), S.passwordTooShort);
      expect(Validators.newPassword('12345678'), S.passwordNeedsLetter);
      expect(Validators.newPassword('onlyletters'), S.passwordNeedsNumber);
      expect(Validators.newPassword('Sunrise2026'), isNull);
      expect(
        Validators.newPassword('नमस्ते2026ab'),
        isNull,
      ); // letters of any script
      expect(
        Validators.newPassword('a1${'x' * 71}'),
        S.passwordTooLong,
      ); // 73 bytes
    });

    test('confirm password and one-time code', () {
      final confirm = Validators.confirmPassword(() => 'Sunrise2026');
      expect(confirm('Sunrise2026'), isNull);
      expect(confirm('Sunrise2027'), S.passwordsDontMatch);
      expect(Validators.otp('123456'), isNull);
      expect(Validators.otp('12345'), S.codeInvalid);
      expect(Validators.otp('12a456'), S.codeInvalid);
    });
  });

  group('Age', () {
    test('turns 18 exactly on the birthday', () {
      final today = DateTime(2026, 11, 26);
      expect(Age.on(DateTime(2008, 11, 27), today), 17);
      expect(Age.on(DateTime(2008, 11, 26), today), 18);
      expect(Age.isAdult(DateTime(2008, 11, 27), today), isFalse);
      expect(Age.isAdult(DateTime(2008, 11, 26), today), isTrue);
    });

    test('29 February birthdays count from 1 March in other years', () {
      expect(Age.on(DateTime(2008, 2, 29), DateTime(2026, 2, 28)), 17);
      expect(Age.on(DateTime(2008, 2, 29), DateTime(2026, 3, 1)), 18);
    });

    test('ISO dates round-trip and impossible dates are rejected', () {
      expect(Age.toIso(DateTime(2000, 5, 7)), '2000-05-07');
      expect(Age.tryParseIso('2000-05-07'), DateTime(2000, 5, 7));
      expect(Age.tryParseIso('2001-02-30'), isNull);
      expect(Age.tryParseIso('07/05/2000'), isNull);
      expect(Age.tryParseIso(null), isNull);
    });
  });
}
