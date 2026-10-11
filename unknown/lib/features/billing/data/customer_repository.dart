import 'package:drift/drift.dart';
import 'package:unknown/core/database/app_database.dart';
import 'package:unknown/features/billing/domain/bill.dart';

abstract interface class CustomerRepository {
  Future<Customer?> lookupByPhone(String e164Phone);
}

final class DriftCustomerRepository implements CustomerRepository {
  DriftCustomerRepository(this._database);

  final AppDatabase _database;

  @override
  Future<Customer?> lookupByPhone(String e164Phone) async {
    final row = await (_database.select(
      _database.customers,
    )..where((table) => table.phoneNumber.equals(e164Phone))).getSingleOrNull();
    if (row == null) return null;
    return Customer(
      id: row.id,
      phoneNumber: row.phoneNumber,
      displayName: row.displayName,
    );
  }

  Future<Customer> upsertForCheckout({
    required String id,
    required String phoneNumber,
    required String displayName,
    required DateTime now,
  }) async {
    final trimmedName = displayName.trim();
    final existing =
        await (_database.select(_database.customers)
              ..where((table) => table.phoneNumber.equals(phoneNumber)))
            .getSingleOrNull();
    if (existing == null) {
      await _database
          .into(_database.customers)
          .insert(
            CustomersCompanion.insert(
              id: id,
              phoneNumber: phoneNumber,
              displayName: trimmedName,
              createdAt: now,
              updatedAt: now,
            ),
          );
      return Customer(
        id: id,
        phoneNumber: phoneNumber,
        displayName: trimmedName,
      );
    } else {
      await (_database.update(
        _database.customers,
      )..where((table) => table.id.equals(existing.id))).write(
        CustomersCompanion(
          displayName: Value(trimmedName),
          updatedAt: Value(now),
        ),
      );
      return Customer(
        id: existing.id,
        phoneNumber: phoneNumber,
        displayName: trimmedName,
      );
    }
  }
}
