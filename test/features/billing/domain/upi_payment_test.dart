import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/billing/domain/upi_payment.dart';

void main() {
  group('UPI reference and payload', () {
    test('generates reference with format BILL-<number>-<suffix>', () {
      final ref = generateUpiReference(42, randomSuffix: 'ABCDEF');
      expect(ref, 'BILL-42-ABCDEF');
    });

    test('generates 6-character Crockford-style uppercase suffix when randomSuffix is omitted', () {
      final ref = generateUpiReference(1);
      final parts = ref.split('-');
      expect(parts.length, 3);
      expect(parts[0], 'BILL');
      expect(parts[1], '1');
      expect(parts[2].length, 6);
      expect(RegExp(r'^[0-9A-Z]+$').hasMatch(parts[2]), isTrue);
    });

    test('builds valid upi://pay URI with exact query parameters and two-decimal paise conversion', () {
      final payload = buildUpiPayload(
        upiId: 'merchant@upi',
        payeeName: 'Sharma General Store',
        amountPaise: 12550, // ₹125.50
        reference: 'BILL-42-ABCDEF',
        billNumber: 42,
      );

      final uri = Uri.parse(payload);
      expect(uri.scheme, 'upi');
      expect(uri.host, 'pay');
      expect(uri.queryParameters['pa'], 'merchant@upi');
      expect(uri.queryParameters['pn'], 'Sharma General Store');
      expect(uri.queryParameters['am'], '125.50');
      expect(uri.queryParameters['cu'], 'INR');
      expect(uri.queryParameters['tr'], 'BILL-42-ABCDEF');
      expect(uri.queryParameters['tn'], 'Bill 42');
    });

    test('correctly formats small amounts and edge amounts without floating-point errors', () {
      final payload1 = buildUpiPayload(
        upiId: 'm@upi',
        payeeName: 'Shop & Co.',
        amountPaise: 1, // 1 paisa = ₹0.01
        reference: 'REF-1',
        billNumber: 1,
      );
      expect(Uri.parse(payload1).queryParameters['am'], '0.01');

      final payload2 = buildUpiPayload(
        upiId: 'm@upi',
        payeeName: 'Shop & Co.',
        amountPaise: 10000000, // ₹100,000.00
        reference: 'REF-2',
        billNumber: 2,
      );
      expect(Uri.parse(payload2).queryParameters['am'], '100000.00');
    });

    test(
      'handles special characters in payee name safely through URI encoding',
      () {
        final payload = buildUpiPayload(
          upiId: 'm@upi',
          payeeName: 'A & B Store / Counter #1',
          amountPaise: 5000,
          reference: 'REF-3',
          billNumber: 3,
        );

        final uri = Uri.parse(payload);
        expect(uri.queryParameters['pn'], 'A & B Store / Counter #1');
      },
    );
  });

  group('Cash suggestions', () {
    test('returns exact amount for ₹0.01 and higher round denominations', () {
      final suggestions = calculateCashSuggestions(1); // 1 paisa
      expect(suggestions.first, 1);
      expect(suggestions, contains(100)); // ₹1
      expect(suggestions, contains(1000)); // ₹10
      expect(suggestions, contains(5000)); // ₹50
      expect(suggestions, contains(10000)); // ₹100
      expect(suggestions, contains(50000)); // ₹500
      expect(suggestions.every((s) => s >= 1), isTrue);
      // Sorted and unique
      expect(suggestions, equals(suggestions.toSet().toList()..sort()));
    });

    test('returns exact and useful higher denominations for exact ₹100 (10000 paise)', () {
      final suggestions = calculateCashSuggestions(10000);
      expect(suggestions.first, 10000); // ₹100
      expect(suggestions, contains(20000)); // ₹200
      expect(suggestions, contains(50000)); // ₹500
      expect(suggestions.every((s) => s >= 10000), isTrue);
      expect(suggestions, equals(suggestions.toSet().toList()..sort()));
    });

    test(
      'returns ₹101 exact, ₹110, ₹150, ₹200, ₹500 for ₹101 (10100 paise)',
      () {
        final suggestions = calculateCashSuggestions(10100);
        expect(suggestions.first, 10100); // ₹101
        expect(suggestions, contains(11000)); // ₹110
        expect(suggestions, contains(15000)); // ₹150
        expect(suggestions, contains(20000)); // ₹200
        expect(suggestions, contains(50000)); // ₹500
        expect(suggestions.every((s) => s >= 10100), isTrue);
        expect(suggestions, equals(suggestions.toSet().toList()..sort()));
      },
    );

    test('returns ₹999 exact, ₹1,000 for ₹999 (99900 paise)', () {
      final suggestions = calculateCashSuggestions(99900);
      expect(suggestions.first, 99900); // ₹999
      expect(suggestions, contains(100000)); // ₹1000
      expect(suggestions.every((s) => s >= 99900), isTrue);
      expect(suggestions, equals(suggestions.toSet().toList()..sort()));
    });

    test('returns ₹1,001 exact, ₹1,010, ₹1,050, ₹1,100, ₹1,500, ₹2,000 for ₹1,001 (100100 paise)', () {
      final suggestions = calculateCashSuggestions(100100);
      expect(suggestions.first, 100100); // ₹1001
      expect(suggestions, contains(101000)); // ₹1010
      expect(suggestions, contains(105000)); // ₹1050
      expect(suggestions, contains(110000)); // ₹1100
      expect(suggestions, contains(150000)); // ₹1500
      expect(suggestions, contains(200000)); // ₹2000
      expect(suggestions.every((s) => s >= 100100), isTrue);
      expect(suggestions, equals(suggestions.toSet().toList()..sort()));
    });
  });
}
