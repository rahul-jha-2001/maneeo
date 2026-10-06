import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/app.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';

void main() {
  testWidgets('home navigation exposes inventory and billing destinations', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(
            _EmptyProductRepository(),
          ),
        ],
        child: const UnknownApp(),
      ),
    );

    expect(find.text('Inventory'), findsWidgets);
    expect(find.text('Billing'), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(2));

    await tester.tap(find.text('Billing'));
    await tester.pumpAndSettle();

    expect(find.text('Billing workspace'), findsOneWidget);
  });
}

final class _EmptyProductRepository implements ProductRepository {
  @override
  Stream<List<Product>> watchProducts({String query = ''}) {
    return Stream.value(const []);
  }

  @override
  Future<Product> adjustStock(StockAdjustment adjustment) =>
      throw UnsupportedError('Not used by this test');

  @override
  Future<Product> createProduct(ProductDraft draft) =>
      throw UnsupportedError('Not used by this test');

  @override
  Future<Product?> findByBarcode(String barcode) async => null;

  @override
  Future<Product?> getById(String id) async => null;

  @override
  Future<List<StockTransaction>> listStockTransactions(String productId) async {
    return const [];
  }

  @override
  Future<Product> updateProduct(Product product) =>
      throw UnsupportedError('Not used by this test');
}
