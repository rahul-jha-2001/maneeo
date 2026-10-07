import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/draft_bill_switcher.dart';
import 'package:unknown/features/billing/presentation/quantity_sheet.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/scanner/presentation/barcode_scanner_view.dart';

export 'package:unknown/features/billing/presentation/draft_bill_switcher.dart'
    show draftBillSwitcherKey;

const createDraftButtonKey = ValueKey('create-draft');
const searchBillingProductKey = ValueKey('search-billing-product');
const billingProductSearchInputKey = ValueKey('billing-product-search-input');
const completeBillButtonKey = ValueKey('complete-bill');
const cancelBillButtonKey = ValueKey('cancel-bill');

typedef BillingScannerBuilder = Widget Function(
  ValueChanged<String> onDetected,
);

final billingScannerBuilderProvider = Provider<BillingScannerBuilder>((ref) {
  return (onDetected) =>
      BarcodeScannerView(onDetected: onDetected, compact: true);
});

class BillingPage extends ConsumerStatefulWidget {
  const BillingPage({super.key});

  @override
  ConsumerState<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends ConsumerState<BillingPage> {
  String? _selectedBillId;
  var _processingScan = false;
  var _searching = false;
  var _waitingForNextScan = false;

  @override
  Widget build(BuildContext context) {
    final drafts = ref.watch(billingDraftsProvider);
    return Material(
      color: Colors.transparent,
      child: drafts.when(
        data: (items) {
          if (items.isEmpty) return _buildEmptyState();
          final active = _activeBill(items);
          return _buildBillingWorkspace(items, active);
        },
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Bill _activeBill(List<Bill> drafts) {
    for (final bill in drafts) {
      if (bill.id == _selectedBillId) return bill;
    }
    return drafts.first;
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.receipt_long_outlined, size: 52),
          const SizedBox(height: 12),
          const Text('No active bills'),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: createDraftButtonKey,
            onPressed: _createDraft,
            icon: const Icon(Icons.add),
            label: const Text('Start a bill'),
          ),
        ],
      ),
    );
  }

  Widget _buildBillingWorkspace(List<Bill> drafts, Bill active) {
    final scannerBuilder = ref.watch(billingScannerBuilderProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Active bill #${active.number}'),
                    DraftBillSwitcher(
                      drafts: drafts,
                      selectedBillId: active.id,
                      onSelected: (id) => setState(() {
                        _selectedBillId = id;
                        _waitingForNextScan = false;
                      }),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: searchBillingProductKey,
                tooltip: 'Search products',
                onPressed: () => _searchForProduct(active),
                icon: const Icon(Icons.search),
              ),
              IconButton.filledTonal(
                tooltip: 'New bill',
                onPressed: _createDraft,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_searching)
            const SizedBox.shrink()
          else if (_waitingForNextScan)
            OutlinedButton.icon(
              key: const ValueKey('scan-next-item'),
              onPressed: () => setState(() => _waitingForNextScan = false),
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan next item'),
            )
          else
            scannerBuilder((value) => _handleScan(active, value)),
          const SizedBox(height: 8),
          Expanded(
            child: active.lines.isEmpty
                ? const Center(child: Text('Scan or search to add a product'))
                : ListView.separated(
                    itemCount: active.lines.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final line = active.lines[index];
                      return ListTile(
                        title: Text(line.productName),
                        subtitle: Text(
                          '${line.baseQuantity} base units • '
                          '${line.sellingOptionLabel}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(Money.fromPaise(line.lineTotalPaise).format()),
                            IconButton(
                              key: ValueKey('remove-line-${line.id}'),
                              onPressed: () => _removeLine(line.id),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Text('Total', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                Text(
                  Money.fromPaise(active.totalPaise).format(),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: cancelBillButtonKey,
                    onPressed: () => _cancel(active),
                    child: const Text('Cancel bill'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: completeBillButtonKey,
                    onPressed: () => _complete(active),
                    child: const Text('Complete bill'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createDraft() async {
    try {
      final created = await ref.read(billingControllerProvider).createDraft();
      if (mounted) setState(() => _selectedBillId = created.id);
    } on Object catch (error) {
      if (mounted) {
        final message = error is AppException
            ? error.message
            : error.toString();
        _showMessage('Could not start bill: $message');
      }
    }
  }

  Future<void> _handleScan(Bill bill, String barcode) async {
    if (_processingScan) return;
    _processingScan = true;
    try {
      final product = await ref
          .read(billingControllerProvider)
          .findByBarcode(barcode);
      if (!mounted) return;
      if (product == null) {
        _showMessage('Product not found');
        return;
      }
      final added = await _addProduct(bill, product);
      if (added && mounted) {
        setState(() => _waitingForNextScan = true);
      }
    } on AppException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      _processingScan = false;
    }
  }

  Future<void> _searchForProduct(Bill bill) async {
    setState(() => _searching = true);
    try {
      final product = await showModalBottomSheet<Product>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const _ProductSearchSheet(),
      );
      if (product != null && mounted) await _addProduct(bill, product);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<bool> _addProduct(Bill bill, Product product) async {
    final controller = ref.read(billingControllerProvider);
    if (!controller.requiresQuantity(product)) {
      await controller.addWholeProduct(billId: bill.id, product: product);
      return true;
    }
    final selection = await showQuantitySheet(
      context: context,
      product: product,
      validate: controller.parseBaseQuantity,
    );
    if (selection == null) return false;
    await controller.addProduct(
      billId: bill.id,
      product: product,
      sellingOption: selection.sellingOption,
      quantityInput: selection.quantityInput,
    );
    return true;
  }

  Future<void> _removeLine(String lineId) async {
    try {
      await ref.read(billingControllerProvider).removeLine(lineId);
    } on AppException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _complete(Bill bill) async {
    try {
      await ref.read(billingControllerProvider).completeBill(bill.id);
      if (!mounted) return;
      setState(() {
        _selectedBillId = null;
        _waitingForNextScan = false;
      });
      _showMessage('Bill #${bill.number} completed');
      final remaining = await ref
          .read(billingRepositoryProvider)
          .watchDrafts()
          .first;
      if (remaining.isEmpty) await _createDraft();
    } on AppException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _cancel(Bill bill) async {
    try {
      await ref.read(billingControllerProvider).cancelDraft(bill.id);
      if (!mounted) return;
      setState(() {
        _selectedBillId = null;
        _waitingForNextScan = false;
      });
      _showMessage('Bill #${bill.number} cancelled');
      final remaining = await ref
          .read(billingRepositoryProvider)
          .watchDrafts()
          .first;
      if (remaining.isEmpty) await _createDraft();
    } on AppException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ProductSearchSheet extends ConsumerStatefulWidget {
  const _ProductSearchSheet();

  @override
  ConsumerState<_ProductSearchSheet> createState() =>
      _ProductSearchSheetState();
}

class _ProductSearchSheetState extends ConsumerState<_ProductSearchSheet> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(inventoryProductsProvider(_query));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.65,
          child: Column(
            children: [
              TextField(
                key: billingProductSearchInputKey,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  labelText: 'Search products',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: products.when(
                  data: (items) => ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final product = items[index];
                      return ListTile(
                        title: Text(product.name),
                        subtitle: Text('${product.stockBaseQuantity} in stock'),
                        onTap: () => Navigator.of(context).pop(product),
                      );
                    },
                  ),
                  error: (error, _) => Center(child: Text('$error')),
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
