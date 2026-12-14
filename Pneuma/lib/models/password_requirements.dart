// These are strength rules, never a list of users' passwords.
// Match Firebase's supported non-alphanumeric characters.
const passwordSymbols = r'''^$*.[]{}()?"!@#%&/\,><':;|_~`''';
const passwordRequirementsMessage =
    'Use at least 8 characters, including a number and a symbol (like ! or @).';

String? newPasswordError(String password) {
  if (password.length < 8 ||
      !RegExp(r'[0-9]').hasMatch(password) ||
      !password.split('').any(passwordSymbols.contains)) {
    return passwordRequirementsMessage;
  }
  return null;
}
