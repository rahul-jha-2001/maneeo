import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/domain/phone_number.dart';

void main() {
  group('PhoneNumber normalization', () {
    test('normalizes ten Indian digits and +91 input to E.164', () {
      expect(normalizeIndianMobile('98765 43210'), '+919876543210');
      expect(normalizeIndianMobile('+91-98765-43210'), '+919876543210');
      expect(normalizeIndianMobile('+919876543210'), '+919876543210');
      expect(normalizeIndianMobile('  9876543210  '), '+919876543210');
    });

    test('rejects short, long, alphabetic, and non-Indian phone input', () {
      for (final value in [
        '98765',
        '919876543210',
        'abcdefghij',
        '+449876543210',
        '',
        '   ',
        '+91123456789',
        '+910123456789',
      ]) {
        expect(
          () => normalizeIndianMobile(value),
          throwsA(isA<ValidationException>()),
          reason: 'Should reject: $value',
        );
      }
    });
  });

  group('CheckoutRequest canonicalIdentity', () {
    test('checkout identity is semantic and stable', () {
      final a = CreditCheckoutRequest(
        customer: const CustomerInput(
          phoneNumber: '+919876543210',
          displayName: ' Ramesh ',
        ),
        creditDueDate: DateTime(2026, 10, 31),
        note: ' monthly account ',
      );
      final b = CreditCheckoutRequest(
        customer: const CustomerInput(
          phoneNumber: '9876543210',
          displayName: 'Ramesh',
        ),
        creditDueDate: DateTime(2026, 10, 31),
        note: 'monthly account',
      );
      expect(a.canonicalIdentity, b.canonicalIdentity);
    });

    test('cash checkout identity normalizes customer and amount', () {
      final a = CashCheckoutRequest(
        amountTenderedPaise: 50000,
        customer: const CustomerInput(
          phoneNumber: '9876543210',
          displayName: 'Anita',
        ),
      );
      final b = CashCheckoutRequest(
        amountTenderedPaise: 50000,
        customer: const CustomerInput(
          phoneNumber: '+919876543210',
          displayName: ' Anita ',
        ),
      );
      expect(a.canonicalIdentity, b.canonicalIdentity);
    });

    test('upi checkout identity trims reference', () {
      final a = const UpiCheckoutRequest(upiReference: '  UPI-REF-12345  ');
      final b = const UpiCheckoutRequest(upiReference: 'UPI-REF-12345');
      expect(a.canonicalIdentity, b.canonicalIdentity);
    });
  });

  group('Bill, Settlement, and Customer domain mapping', () {
    test('settlement methods and statuses deserialize strictly', () {
      expect(SettlementMethod.fromString('cash'), SettlementMethod.cash);
      expect(SettlementMethod.fromString('upi'), SettlementMethod.upi);
      expect(SettlementMethod.fromString('credit'), SettlementMethod.credit);
      expect(
        () => SettlementMethod.fromString('crypto'),
        throwsA(isA<FormatException>()),
      );

      expect(SettlementStatus.fromString('paid'), SettlementStatus.paid);
      expect(
        SettlementStatus.fromString('outstanding'),
        SettlementStatus.outstanding,
      );
      expect(
        () => SettlementStatus.fromString('pending'),
        throwsA(isA<FormatException>()),
      );
    });

    test(
      'bill supports nullable settlement and customer for historical bills',
      () {
        final bill = Bill(
          id: 'bill-1',
          number: 1,
          status: BillStatus.completed,
          lines: const [],
          createdAt: DateTime.utc(2026, 10, 1),
          updatedAt: DateTime.utc(2026, 10, 1),
          completedAt: DateTime.utc(2026, 10, 1),
          displayName: null,
          customer: null,
          settlement: null,
        );
        expect(bill.settlement, isNull);
        expect(bill.customer, isNull);
        expect(bill.displayName, isNull);
      },
    );

    test('bill page holds items and opaque nextCursor', () {
      const page = BillPage(items: [], nextCursor: 'opaque-token');
      expect(page.items, isEmpty);
      expect(page.nextCursor, 'opaque-token');
    });
  });
}
