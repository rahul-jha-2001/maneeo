import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/l10n/app_localizations_en.dart';
import 'package:unknown/l10n/app_localizations_hi.dart';
import 'package:unknown/l10n/app_localizations_or.dart';

void main() {
  final en = AppLocalizationsEn();
  final hi = AppLocalizationsHi();
  final or = AppLocalizationsOr();

  test('item counts pluralize in English and keep the count in hi and or', () {
    expect(en.billingItemCount(1), '1 item');
    expect(en.billingItemCount(3), '3 items');
    expect(hi.billingItemCount(3), contains('3'));
    expect(or.billingItemCount(3), contains('3'));
  });

  test('cancel dialog message carries the bill label and plural count', () {
    expect(
      en.billingCancelBillBody('Bill #7', 1),
      'Are you sure you want to cancel Bill #7 (1 item)? '
      'This action cannot be undone.',
    );
    expect(hi.billingCancelBillBody('बिल #7', 2), contains('2'));
    expect(or.billingCancelBillBody('ବିଲ୍ #7', 2), contains('ବିଲ୍ #7'));
  });

  test('bill labels use server number, then ordinal, then draft', () {
    expect(_bill(number: 12).numberLabelFor(en), 'Bill #12');
    expect(_bill(localOrdinal: 3).numberLabelFor(en), 'New bill 3');
    expect(_bill().numberLabelFor(en), 'Draft');
    expect(_bill(number: 12).numberLabelFor(hi), 'बिल #12');
  });

  test('customer bill counts pluralize', () {
    expect(en.customersOpenBills(1), '1 open bill');
    expect(en.customersOpenBills(4), '4 open bills');
    expect(hi.customersOpenBills(4), contains('4'));
  });
}

Bill _bill({int? number, int? localOrdinal}) => Bill(
  id: 'b1',
  status: BillStatus.draft,
  lines: const [],
  version: 1,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  number: number,
  localOrdinal: localOrdinal,
);
