import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';
import 'package:unknown/features/inventory/presentation/stock_entry_sheet.dart';
import 'package:unknown/features/scanner/presentation/barcode_scanner_view.dart';

const inventorySearchKey = ValueKey('inventory-search');
const addProductButtonKey = ValueKey('add-product');
const inventoryScanButtonKey = ValueKey('scan-product');

typedef InventoryScannerBuilder = Widget Function(
  ValueChanged<String> onDetected,
);

final inventoryScannerBuilderProvider = Provider<InventoryScannerBuilder>((
  ref,
) {
  return (onDetected) => BarcodeScannerView(onDetected: onDetected);
});

class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(inventoryProductsProvider(_query));
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: inventorySearchKey,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      hintText: 'Search inventory',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.filledTonal(
                  key: inventoryScanButtonKey,
                  tooltip: 'Scan product',
                  onPressed: () => _openScanner(context),
                  icon: const Icon(Icons.qr_code_scanner),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: addProductButtonKey,
                  onPressed: () => _openProductForm(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Add product'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: products.when(
                data: (items) => items.isEmpty
                    ? const _EmptyInventory()
                    : ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _ProductTile(
                          product: items[index],
                          onTap: () =>
                              _openProductForm(context, product: items[index]),
                          onAddStock: () =>
                              _openStockEntry(context, items[index]),
                        ),
                      ),
                error: (error, _) =>
                    Center(child: Text('Could not load inventory: $error')),
                loading: () => const Center(child: CircularProgressIndicator()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openProductForm(
    BuildContext context, {
    Product? product,
  }) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ProductFormPage(product: product)),
    );
  }

  Future<void> _openScanner(BuildContext context) async {
    final scannerBuilder = ref.read(inventoryScannerBuilderProvider);
    final barcode = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _InventoryScannerPage(scannerBuilder: scannerBuilder),
      ),
    );
    if (!mounted || barcode == null) return;
    await _resolveBarcode(barcode);
  }

  Future<void> _resolveBarcode(String barcode) async {
    try {
      final product = await ref
          .read(productRepositoryProvider)
          .findByBarcode(barcode);
      if (!mounted) return;
      if (product != null) {
        await _openStockEntry(context, product);
      } else {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ProductFormPage(initialBarcode: barcode),
          ),
        );
      }
    } on AppException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () => _resolveBarcode(barcode),
          ),
        ),
      );
    }
  }

  Future<void> _openStockEntry(BuildContext context, Product product) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StockEntrySheet(product: product),
    );
  }
}

class _InventoryScannerPage extends StatefulWidget {
  const _InventoryScannerPage({required this.scannerBuilder});

  final InventoryScannerBuilder scannerBuilder;

  @override
  State<_InventoryScannerPage> createState() => _InventoryScannerPageState();
}

class _InventoryScannerPageState extends State<_InventoryScannerPage> {
  var _handled = false;

  void _handleScan(String value) {
    if (_handled) return;
    _handled = true;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan product')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: widget.scannerBuilder(_handleScan),
      ),
    );
  }
}

class _EmptyInventory extends StatelessWidget {
  const _EmptyInventory();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inventory_2_outlined, size: 48),
          SizedBox(height: 12),
          Text('No products yet'),
          SizedBox(height: 4),
          Text('Add your first product'),
        ],
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.onTap,
    required this.onAddStock,
  });

  final Product product;
  final VoidCallback onTap;
  final VoidCallback onAddStock;

  @override
  Widget build(BuildContext context) {
    final imagePath = product.imagePath;
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: imagePath != null && File(imagePath).existsSync()
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(imagePath),
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                ),
              )
            : const CircleAvatar(child: Icon(Icons.inventory_2_outlined)),
        title: Text(product.name),
        subtitle: Text(
          '${product.stockBaseQuantity} ${product.baseUnit.name} • '
          '${Money.fromPaise(product.defaultSellingPricePaise).format()}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (product.isLowStock)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.warning_amber_rounded),
              ),
            IconButton(
              key: ValueKey('add-stock-${product.id}'),
              tooltip: 'Add or correct stock',
              onPressed: onAddStock,
              icon: const Icon(Icons.add_box_outlined),
            ),
          ],
        ),
      ),
    );
  }
}
