import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/billing/presentation/workspace/product_search_sheet.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/l10n/app_localizations.dart';

void main() {
  Product makeProduct({
    required String id,
    required String name,
    required int stock,
  }) => Product(
    id: id,
    name: name,
    costPricePaise: 1000,
    defaultSellingPricePaise: 1500,
    baseUnit: BaseUnit.piece,
    stockBaseQuantity: stock,
    sellingOptions: const [],
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  testWidgets('allows selecting zero and negative stock products', (
    tester,
  ) async {
    final products = [
      makeProduct(id: 'p-neg', name: 'Negative Soap', stock: -3),
      makeProduct(id: 'p-zero', name: 'Zero Tea', stock: 0),
    ];

    Product? picked;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingProductSearchProvider.overrideWith(
            (ref, query) async => products,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  picked = await showModalBottomSheet<Product>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const ProductSearchSheet(),
                  );
                },
                child: const Text('Open Search'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Search'));
    await tester.pumpAndSettle();

    expect(find.text('Negative Soap'), findsOneWidget);
    expect(find.text('Stock: -3 • ₹15.00'), findsOneWidget);
    expect(find.text('Zero Tea'), findsOneWidget);
    expect(find.text('Stock: 0 • ₹15.00'), findsOneWidget);

    await tester.tap(find.text('Negative Soap'));
    await tester.pumpAndSettle();

    expect(picked?.id, 'p-neg');
  });
}
