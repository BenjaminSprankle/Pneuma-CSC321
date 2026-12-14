import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/models/password_requirements.dart';

void main() {
  test(
    'new passwords need eight characters, a digit and a Firebase symbol',
    () {
      for (final password in [
        'abcde1!',
        'abcdefgh!',
        'abcdefgh1',
        'abcdef1 ',
        'abcdef1🙂',
      ]) {
        expect(newPasswordError(password), isNotNull, reason: password);
      }
      for (final password in ['abcdef1!', '1234567@', 'a long phrase 2#']) {
        expect(newPasswordError(password), isNull, reason: password);
      }
      for (final symbol in passwordSymbols.split('')) {
        expect(newPasswordError('abcdef1$symbol'), isNull);
      }
    },
  );
}
