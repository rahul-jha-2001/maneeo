const String joinCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const int joinCodeLength = 6;

final Set<String> _alphabetSet = joinCodeAlphabet.split('').toSet();

String normalizeJoinCode(String code) {
  return code.trim().toUpperCase();
}

bool isValidJoinCode(String code) {
  final normalized = normalizeJoinCode(code);
  if (normalized.length != joinCodeLength) {
    return false;
  }
  for (final char in normalized.split('')) {
    if (!_alphabetSet.contains(char)) {
      return false;
    }
  }
  return true;
}
