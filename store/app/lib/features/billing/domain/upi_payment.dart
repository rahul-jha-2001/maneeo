import 'dart:math';

const _crockfordAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

String generateUpiReference(
  int billNumber, {
  String? randomSuffix,
  String prefix = 'BILL',
}) {
  final suffix = randomSuffix ?? _generateRandomCrockford(6);
  return '$prefix-$billNumber-$suffix';
}

String _generateRandomCrockford(int length) {
  final random = Random();
  final buffer = StringBuffer();
  for (var i = 0; i < length; i++) {
    buffer.write(_crockfordAlphabet[random.nextInt(_crockfordAlphabet.length)]);
  }
  return buffer.toString();
}

String buildUpiPayload({
  required String upiId,
  required String payeeName,
  required int amountPaise,
  required String reference,
  required int billNumber,
  String? transactionNote,
}) {
  final rupees = amountPaise ~/ 100;
  final paise = amountPaise % 100;
  final amountStr = '$rupees.${paise.toString().padLeft(2, '0')}';

  return Uri(
    scheme: 'upi',
    host: 'pay',
    queryParameters: {
      'pa': upiId,
      'pn': payeeName,
      'am': amountStr,
      'cu': 'INR',
      'tr': reference,
      'tn': transactionNote ?? 'Bill $billNumber',
    },
  ).toString();
}

List<int> calculateCashSuggestions(int totalPaise) {
  if (totalPaise <= 0) return const [0];

  final results = <int>{totalPaise};

  // Indian cash note steps in paise: ₹1, ₹10, ₹20, ₹50, ₹100, ₹200, ₹500, ₹1000, ₹2000
  final steps = [
    100, // ₹1
    1000, // ₹10
    2000, // ₹20
    5000, // ₹50
    10000, // ₹100
    20000, // ₹200
    50000, // ₹500
    100000, // ₹1000
    200000, // ₹2000
  ];

  for (final step in steps) {
    if (totalPaise < step) {
      results.add(step);
    } else {
      final nextMultiple = ((totalPaise + step - 1) ~/ step) * step;
      if (nextMultiple >= totalPaise) {
        results.add(nextMultiple);
      }
    }
  }

  // Also include next round 50s and 100s above total
  final nextTen = ((totalPaise + 999) ~/ 1000) * 1000;
  if (nextTen > totalPaise) results.add(nextTen);

  final nextFifty = ((totalPaise + 4999) ~/ 5000) * 5000;
  if (nextFifty > totalPaise) results.add(nextFifty);

  final nextHundred = ((totalPaise + 9999) ~/ 10000) * 10000;
  if (nextHundred > totalPaise) results.add(nextHundred);

  final sorted = results.toList()..sort();
  return sorted;
}
