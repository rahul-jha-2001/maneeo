import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart' as quantity;
import 'package:unknown/core/models/quantity.dart' show formatQuantity;
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/presentation/quantity_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/all_bills_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/bill_cart.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_action_bar.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_header.dart';
import 'package:unknown/features/billing/presentation/workspace/recent_bill_bar.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:uuid/uuid.dart';

export 'package:unknown/features/billing/presentation/workspace/billing_action_bar.dart'
    show completeBillButtonKey, searchBillingProductKey;
export 'package:unknown/features/billing/presentation/workspace/billing_header.dart'
    show billingOverflowMenuKey;
export 'package:unknown/features/billing/presentation/workspace/recent_bill_bar.dart'
    show allBillsButtonKey, createDraftButtonKey;

const cancelBillButtonKey = ValueKey('cancel-bill');
const billingProductSearchInputKey = ValueKey('billing-product-search-input');
const editLineQuantityInputKey = ValueKey('edit-line-quantity-input');
const editLineQuantitySaveKey = ValueKey('edit-line-quantity-save');

typedef BillingScannerBuilder = Widget Function(
  ValueChanged<String> onDetected,
);

final billingScannerBuilderProvider = Provider<BillingScannerBuilder>((ref) {
  return (onDetected) =>
      BarcodeScannerView(onDetected: onDetected, compact: true);
});

class BillingPage extends ConsumerStatefulWidget {
  const BillingPage({super.key, this.onPay});

  final VoidCallback? onPay;

  @override
  ConsumerState<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends ConsumerState<BillingPage> {
  var _searching = false;
  var _promptingQuantity = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(billingWorkspaceControllerProvider.notifier).loadInitial();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(billingWorkspaceControllerProvider, (prev, next) {
      if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showMessage(next.errorMessage!);
      }
    });

    final state = ref.watch(billingWorkspaceControllerProvider);
    final sessionState = ref.watch(sessionControllerProvider);
    final currentStore = sessionState is SessionReady
        ? sessionState.selectedStore
        : null;

    final canComplete = currentStore?.can('billing.complete') ?? false;
    final active = state.activeBill ?? state.drafts.firstOrNull;

    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          if (currentStore != null)
            BillingHeader(
              selectedStore: currentStore,
              activeBill: active,
              hasMultipleStores:
                  sessionState is SessionReady &&
                  sessionState.allStores.length > 1,
              onRenameBill: (name) => active != null
                  ? ref
                      .read(billingWorkspaceControllerProvider.notifier)
                      .renameActiveBill(name)
                  : null,
              onCancelBill: () =>
                  active != null ? _showCancelDialog(active) : null,
              onSwitchStore: () => _showSwitchStoreDialog(sessionState),
              onSignOut: () =>
                  ref.read(sessionControllerProvider.notifier).signOut(),
            ),
          if (state.isLoading && state.drafts.isEmpty)
            const Expanded(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (state.drafts.isEmpty)
            Expanded(child: _buildEmptyState())
          else ...[
            RecentBillBar(
              drafts: state.drafts,
              activeBillId: active?.id,
              onSelectBill: (id) => ref
                  .read(billingWorkspaceControllerProvider.notifier)
                  .activateBill(id),
              onOpenAllBills: () => _showAllBillsSheet(context, state, active!),
              onNewBill: _startBill,
            ),
            if (state.mutationInFlight)
              const LinearProgressIndicator(minHeight: 2),
            if (_searching || _promptingQuantity || state.isScannerPaused)
              const SizedBox.shrink()
            else if (active != null)
              ref.watch(billingScannerBuilderProvider)(
                (barcode) => _handleScan(active, barcode),
              ),
            if (active != null) ...[
              Expanded(
                child: BillCart(
                  bill: active,
                  isBusy: state.mutationInFlight,
                  highlightedLineId: state.lastAddedLineId,
                  onIncrementLine: (line) => ref
                      .read(billingWorkspaceControllerProvider.notifier)
                      .updateActiveBillLineQuantity(
                        line.id,
                        line.baseQuantity + line.baseUnitsPerInputUnit,
                      ),
                  onDecrementLine: (line) => _decrementLine(line),
                  onDeleteLine: (line) => ref
                      .read(billingWorkspaceControllerProvider.notifier)
                      .removeActiveBillLine(line.id),
                  onEditQuantity: (line) => _showEditQuantityDialog(line),
                ),
              ),
              if (currentStore != null)
                BillingActionBar(
                  bill: active,
                  canCheckout: canComplete,
                  onSearchItem: () => _searchForProduct(active),
                  onPay: () => _handlePay(active),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _startBill() async {
    try {
      await ref
          .read(billingWorkspaceControllerProvider.notifier)
          .createOrReuseEmptyDraft();
    } catch (_) {
      // Handled and displayed via controller error state
    }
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
            onPressed: _startBill,
            icon: const Icon(Icons.add),
            label: const Text('Start a bill'),
          ),
        ],
      ),
    );
  }

  void _decrementLine(BillLine line) {
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    if (line.baseQuantity <= line.baseUnitsPerInputUnit) {
      controller.removeActiveBillLine(line.id);
    } else {
      controller.updateActiveBillLineQuantity(
        line.id,
        line.baseQuantity - line.baseUnitsPerInputUnit,
      );
    }
  }

  Future<void> _handleScan(Bill bill, String barcode) async {
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    final resolution = await controller.acceptDetection(barcode);
    if (!mounted) return;

    if (resolution is ScanResolutionNotFound) {
      _showMessage('Product not found');
    } else if (resolution is ScanResolutionNeedsQuantity) {
      setState(() => _promptingQuantity = true);
      controller.pauseScanner(ScannerPauseReason.sheetOpen);
      try {
        final selection = await showQuantitySheet(
          context: context,
          product: resolution.product,
          validate: (option, input) {
            try {
              return quantity.parseBaseQuantity(
                input: input,
                baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
              );
            } on ArgumentError catch (error) {
              if (error.message.toString().contains('cannot be represented')) {
                throw const ValidationException(
                  'Quantity is smaller than the base unit',
                );
              }
              throw const ValidationException('Enter a positive quantity');
            }
          },
        );
        if (selection != null) {
          final baseQuantity = quantity.parseBaseQuantity(
            input: selection.quantityInput,
            baseUnitsPerInputUnit: selection.sellingOption.baseUnitsPerInputUnit,
          );
          await controller.addResolvedProduct(
            session: resolution.session,
            product: resolution.product,
            sellingOption: selection.sellingOption,
            baseQuantity: baseQuantity,
          );
        }
      } finally {
        controller.resumeScanner(ScannerPauseReason.sheetOpen);
        if (mounted) setState(() => _promptingQuantity = false);
      }
    } else if (resolution is ScanResolutionRejected) {
      _showMessage(resolution.reason);
    }
  }

  Future<void> _searchForProduct(Bill bill) async {
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    setState(() => _searching = true);
    controller.pauseScanner(ScannerPauseReason.sheetOpen);
    try {
      final product = await showModalBottomSheet<Product>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const _ProductSearchSheet(),
      );
      if (product != null && mounted) {
        await _addProductFromSearch(bill, product);
      }
    } finally {
      controller.resumeScanner(ScannerPauseReason.sheetOpen);
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _addProductFromSearch(Bill bill, Product product) async {
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    if (!requiresQuantity(product)) {
      final session = ScanSession(
        id: const Uuid().v4(),
        billId: bill.id,
        billVersion: bill.version,
        barcode: product.barcode ?? '',
        detectedAt: DateTime.now().toUtc(),
        generation: ref.read(billingWorkspaceControllerProvider).generation,
      );
      await controller.addResolvedProduct(
        session: session,
        product: product,
        sellingOption: product.sellingOptions.single,
        baseQuantity: 1,
      );
      return;
    }

    setState(() => _promptingQuantity = true);
    controller.pauseScanner(ScannerPauseReason.sheetOpen);
    try {
      final selection = await showQuantitySheet(
        context: context,
        product: product,
        validate: (option, input) {
          try {
            return quantity.parseBaseQuantity(
              input: input,
              baseUnitsPerInputUnit: option.baseUnitsPerInputUnit,
            );
          } on ArgumentError catch (error) {
            if (error.message.toString().contains('cannot be represented')) {
              throw const ValidationException(
                'Quantity is smaller than the base unit',
              );
            }
            throw const ValidationException('Enter a positive quantity');
          }
        },
      );
      if (selection != null) {
        final baseQuantity = quantity.parseBaseQuantity(
          input: selection.quantityInput,
          baseUnitsPerInputUnit: selection.sellingOption.baseUnitsPerInputUnit,
        );
        final session = ScanSession(
          id: const Uuid().v4(),
          billId: bill.id,
          billVersion: bill.version,
          barcode: product.barcode ?? '',
          detectedAt: DateTime.now().toUtc(),
          generation: ref.read(billingWorkspaceControllerProvider).generation,
        );
        await controller.addResolvedProduct(
          session: session,
          product: product,
          sellingOption: selection.sellingOption,
          baseQuantity: baseQuantity,
        );
      }
    } finally {
      controller.resumeScanner(ScannerPauseReason.sheetOpen);
      if (mounted) setState(() => _promptingQuantity = false);
    }
  }

  Future<void> _showEditQuantityDialog(BillLine line) async {
    final currentFormatted = formatQuantity(
      baseQuantity: line.baseQuantity,
      baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
    );
    final controller = TextEditingController(text: currentFormatted);
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: currentFormatted.length,
    );
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submit() async {
              try {
                final newBaseQuantity = quantity.parseBaseQuantity(
                  input: controller.text,
                  baseUnitsPerInputUnit: line.baseUnitsPerInputUnit,
                );
                Navigator.of(dialogContext).pop();
                await ref
                    .read(billingWorkspaceControllerProvider.notifier)
                    .updateActiveBillLineQuantity(line.id, newBaseQuantity);
              } on AppException catch (e) {
                setDialogState(() {
                  errorText = e.message;
                });
              } on ArgumentError {
                setDialogState(() {
                  errorText = 'Enter a valid quantity';
                });
              }
            }

            return AlertDialog(
              title: Text('Edit quantity for ${line.productName}'),
              content: TextField(
                key: editLineQuantityInputKey,
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Quantity (${line.sellingOptionLabel})',
                  border: const OutlineInputBorder(),
                  errorText: errorText,
                ),
                onSubmitted: (_) => submit(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  key: editLineQuantitySaveKey,
                  onPressed: submit,
                  child: const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showRenameDialog(Bill bill) async {
    final controller = TextEditingController(text: bill.displayName ?? '');
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Rename Bill'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Bill Name',
            hintText: 'e.g. VIP Counter',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final trimmed = controller.text.trim();
              Navigator.of(dialogCtx).pop();
              await ref
                  .read(billingWorkspaceControllerProvider.notifier)
                  .renameActiveBill(trimmed.isEmpty ? null : trimmed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCancelDialog(Bill bill) async {
    final count = bill.lines.length;
    final countLabel = '$count ${count == 1 ? 'item' : 'items'}';
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Cancel Bill?'),
        content: Text(
          'Are you sure you want to cancel Bill #${bill.number} ($countLabel)? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Keep Bill'),
          ),
          FilledButton(
            key: cancelBillButtonKey,
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              await ref
                  .read(billingWorkspaceControllerProvider.notifier)
                  .cancelActiveBill();
              if (mounted) {
                _showMessage('Bill #${bill.number} cancelled');
              }
            },
            child: const Text('Cancel Bill'),
          ),
        ],
      ),
    );
  }

  void _showAllBillsSheet(
    BuildContext context,
    BillingWorkspaceState state,
    Bill active,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AllBillsSheet(
        drafts: state.drafts,
        activeBillId: active.id,
        isLoadingMore: state.isLoadingMore,
        nextCursor: state.nextCursor,
        onSelectBill: (id) => ref
            .read(billingWorkspaceControllerProvider.notifier)
            .activateBill(id),
        onLoadMore: () => ref
            .read(billingWorkspaceControllerProvider.notifier)
            .loadMoreDrafts(),
        onNewBill: _startBill,
      ),
    );
  }

  void _showSwitchStoreDialog(SessionState sessionState) {
    if (sessionState is! SessionReady || sessionState.allStores.length <= 1) {
      return;
    }
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Switch Store'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: sessionState.allStores.length,
            itemBuilder: (context, index) {
              final store = sessionState.allStores[index];
              final isCurrent =
                  store.storeId == sessionState.selectedStore.storeId;
              return ListTile(
                title: Text(store.storeName),
                subtitle: Text(store.roleBadgeLabel),
                trailing: isCurrent ? const Icon(Icons.check) : null,
                onTap: () {
                  Navigator.of(dialogCtx).pop();
                  if (!isCurrent) {
                    ref
                        .read(sessionControllerProvider.notifier)
                        .selectStore(store.storeId);
                  }
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _handlePay(Bill bill) async {
    if (widget.onPay != null) {
      widget.onPay!();
      return;
    }
    try {
      await ref
          .read(billingWorkspaceControllerProvider.notifier)
          .checkoutActiveBill(
            CashCheckoutRequest(amountTenderedPaise: bill.totalPaise),
          );
      if (mounted) {
        _showMessage('Bill #${bill.number} completed');
      }
    } on AppException catch (e) {
      if (mounted) {
        _showMessage(e.message);
      }
    } catch (e) {
      if (mounted) {
        _showMessage(e.toString());
      }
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
