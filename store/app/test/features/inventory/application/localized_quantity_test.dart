import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';
import 'package:maneeo/l10n/app_localizations_en.dart';
import 'package:maneeo/l10n/app_localizations_hi.dart';
import 'package:maneeo/l10n/app_localizations_or.dart';

void main() {
  final en = AppLocalizationsEn();
  final hi = AppLocalizationsHi();
  final or = AppLocalizationsOr();

  group('formatBaseQuantity with localizations', () {
    test('English keeps the existing singular and plural wording', () {
      expect(formatBaseQuantity(BaseUnit.piece, 1, l10n: en), '1 item');
      expect(formatBaseQuantity(BaseUnit.piece, -1, l10n: en), '-1 item');
      expect(formatBaseQuantity(BaseUnit.piece, 5, l10n: en), '5 items');
      expect(formatBaseQuantity(BaseUnit.piece, -5, l10n: en), '-5 items');
      expect(
        formatBaseQuantity(BaseUnit.piece, 5, l10n: en),
        formatBaseQuantity(BaseUnit.piece, 5),
      );
    });

    test('Hindi and Odia translate the item word and keep the number', () {
      expect(formatBaseQuantity(BaseUnit.piece, 5, l10n: hi), '5 आइटम');
      expect(formatBaseQuantity(BaseUnit.piece, -1, l10n: hi), '-1 आइटम');
      expect(formatBaseQuantity(BaseUnit.piece, 1, l10n: or), '1 ଆଇଟମ୍');
      expect(formatBaseQuantity(BaseUnit.piece, -1, l10n: or), '-1 ଆଇଟମ୍');
    });

    test('metric units stay as symbols in every language', () {
      expect(formatBaseQuantity(BaseUnit.gram, 2500, l10n: hi), '2.5 kg');
      expect(formatBaseQuantity(BaseUnit.millilitre, 500, l10n: or), '500 ml');
    });
  });

  group('plural messages', () {
    test('contains-items picks the singular only for exactly one', () {
      expect(en.inventoryContainsItems(1, '1'), 'Contains 1 item');
      expect(en.inventoryContainsItems(10, '10'), 'Contains 10 items');
      expect(hi.inventoryContainsItems(1, '1'), 'इसमें 1 आइटम है');
      expect(hi.inventoryContainsItems(10, '10'), 'इसमें 10 आइटम हैं');
    });

    test('consequence keeps the pack name and amount placeholders', () {
      final text = hi.inventoryConsequenceItems(10, 'Box', '10');
      expect(text, contains('Box'));
      expect(text, contains('10'));
    });
  });

  group('role labels', () {
    final owner = StoreMembershipSummary(
      storeId: 's',
      storeName: 'Shop',
      isOwner: true,
      roles: const {},
      permissions: const {},
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: DateTime(2026),
    );
    final cashier = StoreMembershipSummary(
      storeId: 's',
      storeName: 'Shop',
      isOwner: false,
      roles: const {'cashier'},
      permissions: const {},
      membershipStatus: 'active',
      membershipVersion: 1,
      createdAt: DateTime(2026),
    );

    test('English badge equals the unlocalized label', () {
      expect(owner.roleBadgeLabelFor(en), owner.roleBadgeLabel);
      expect(cashier.roleBadgeLabelFor(en), cashier.roleBadgeLabel);
    });

    test('Hindi and Odia badges are translated', () {
      expect(owner.roleBadgeLabelFor(hi), 'मालिक');
      expect(cashier.roleBadgeLabelFor(or), 'କ୍ୟାସିଅର୍');
    });

    test('unknown access request statuses fall back to uppercase raw text', () {
      expect(accessRequestStatusLabel(en, 'pending'), 'PENDING');
      expect(accessRequestStatusLabel(hi, 'weird'), 'WEIRD');
    });
  });
}
