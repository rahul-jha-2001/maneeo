import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maneeo/core/providers/repository_providers.dart';

import '../../features/inventory/presentation/inventory_page_test.dart'
    show FakeProductRepository, product;

void main() {
  test('lists every product below zero, past the first page', () async {
    final products = [
      for (var i = 0; i < 230; i++) product(name: 'Item $i', stock: -1),
      product(name: 'In stock', stock: 4),
    ];
    final container = ProviderContainer(
      overrides: [
        productRepositoryProvider.overrideWithValue(
          FakeProductRepository(products),
        ),
      ],
    );
    addTearDown(container.dispose);

    final listed = await container.read(belowZeroProductsProvider.future);

    expect(listed, hasLength(230));
    expect(listed.map((p) => p.name), isNot(contains('In stock')));
  });
}
