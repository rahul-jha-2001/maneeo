import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/errors/error_messages.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/inventory/presentation/barcode_capture_page.dart';
import 'package:maneeo/features/inventory/presentation/below_zero_products_page.dart';
import 'package:maneeo/features/inventory/presentation/inactive_products_page.dart';
import 'package:maneeo/features/inventory/presentation/inventory_offline_guard.dart';
import 'package:maneeo/features/inventory/presentation/product_form_page.dart';
import 'package:maneeo/features/inventory/presentation/product_thumbnail.dart';
import 'package:maneeo/features/inventory/presentation/product_restore_flow.dart';
import 'package:maneeo/features/inventory/presentation/receive_stock_page.dart';
import 'package:maneeo/features/inventory/presentation/stock_ledger_sheet.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';

export 'package:maneeo/features/inventory/presentation/barcode_capture_page.dart'
    show
        InventoryScannerBuilder,
        inventoryScannerBuilderProvider,
        BarcodeCapturePage;

const inventorySearchKey = ValueKey('inventory-search');
const addProductButtonKey = ValueKey('add-product');
const inventoryScanButtonKey = ValueKey('scan-product');
const belowZeroProductsButtonKey = ValueKey('below-zero-products');
const inactiveProductsButtonKey = ValueKey('inactive-products');

final searchDebounceDurationProvider = Provider<Duration>((ref) {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return Duration.zero;
  }
  return const Duration(milliseconds: 300);
});

class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage> {
  var _query = '';
  Timer? _debounceTimer;
  final ScrollController _scrollController = ScrollController();
  List<Product>? _pagedItems;
  String? _pagedQuery;
  List<Product>? _lastProviderData;
  var _isLoadingMore = false;
  var _hasMore = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200) {
      if (_hasMore && !_isLoadingMore) {
        _loadMore();
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);
    // The search can change while a page is in flight; that page then belongs
    // to a list that is no longer on screen and must not be appended to it.
    final query = _query;
    try {
      final currentCount = _pagedItems?.length ?? 0;
      final nextBatch = await ref
          .read(productRepositoryProvider)
          .listProducts(query: query, offset: currentCount, limit: 50);
      if (mounted && query == _query) {
        setState(() {
          _pagedItems = [...?_pagedItems, ...nextBatch];
          _hasMore = nextBatch.length >= 50;
        });
      }
    } catch (error) {
      // hasMore stays set, so the Load more button remains as the retry.
      if (mounted && query == _query) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                error is AppException
                    ? userMessageFor(context.l10n, error)
                    : context.l10n.inventoryLoadMoreFailed,
              ),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    final debounceDuration = ref.read(searchDebounceDurationProvider);
    if (debounceDuration == Duration.zero) {
      setState(() {
        _query = value;
        _pagedItems = null;
        _pagedQuery = null;
      });
      return;
    }
    _debounceTimer = Timer(debounceDuration, () {
      if (mounted) {
        setState(() {
          _query = value;
          _pagedItems = null;
          _pagedQuery = null;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(inventoryProductsProvider(_query));
    final sessionState = ref.watch(sessionControllerProvider);
    final currentStore = sessionState is SessionReady
        ? sessionState.selectedStore
        : null;
    // A confirmed offline hint or an expired cached window makes the whole
    // surface read-only; backend errors stay authoritative when the hint is
    // wrong.
    final writesBlocked = watchInventoryWritesBlocked(ref);
    final canWriteCatalog =
        (currentStore?.can('catalog.write') ?? false) && !writesBlocked;
    final canAdjustStock =
        (currentStore?.can('inventory.adjust') ?? false) && !writesBlocked;
    final stockSyncedAt = ref.watch(syncControllerProvider).stock.lastSyncedAt;
    final cachedStockLabel =
        shouldShowCachedStockLabel(
          writesBlocked: writesBlocked,
          syncedAt: stockSyncedAt,
        )
        ? formatCachedStockLabel(stockSyncedAt!, l10n: context.l10n)
        : null;

    // Room under the last row so the Add product button never covers it.
    final listPadding = EdgeInsets.only(bottom: canWriteCatalog ? 88 : 16);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: canWriteCatalog
          ? FloatingActionButton.extended(
              key: addProductButtonKey,
              onPressed: () => _openProductForm(context),
              icon: const Icon(Icons.add),
              label: Text(context.l10n.inventoryAddProduct),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: inventorySearchKey,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: context.l10n.inventorySearchHint,
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.filledTonal(
                  key: inventoryScanButtonKey,
                  tooltip: context.l10n.inventoryScanProduct,
                  onPressed: writesBlocked ? null : () => _openScanner(context),
                  icon: const Icon(Icons.qr_code_scanner),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  key: belowZeroProductsButtonKey,
                  tooltip: context.l10n.inventoryBelowZeroTooltip,
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const BelowZeroProductsPage(),
                    ),
                  ),
                  icon: const Icon(Icons.trending_down),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  key: inactiveProductsButtonKey,
                  tooltip: context.l10n.inventoryInactiveProductsTooltip,
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const InactiveProductsPage(),
                    ),
                  ),
                  icon: const Icon(Icons.visibility_off_outlined),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (writesBlocked) ...[
              const InventoryOfflineNotice(),
              const SizedBox(height: 12),
            ],
            Expanded(
              child: products.when(
                data: (items) {
                  if (_pagedQuery != _query ||
                      _pagedItems == null ||
                      !identical(_lastProviderData, items)) {
                    _lastProviderData = items;
                    _pagedQuery = _query;
                    _pagedItems = List<Product>.from(items);
                    _hasMore = items.length >= 50;
                  }
                  final displayItems = _pagedItems ?? items;
                  return RefreshIndicator(
                    onRefresh: () async {
                      _pagedItems = null;
                      _pagedQuery = null;
                      _lastProviderData = null;
                      ref.invalidate(inventoryProductsProvider);
                      await ref.read(inventoryProductsProvider(_query).future);
                    },
                    child: displayItems.isEmpty
                        ? ListView(
                            padding: listPadding,
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 120),
                              _EmptyInventory(
                                query: _query.trim(),
                                canAddProducts: canWriteCatalog,
                              ),
                            ],
                          )
                        : ListView.separated(
                            controller: _scrollController,
                            padding: listPadding,
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: displayItems.length + (_hasMore ? 1 : 0),
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              if (index == displayItems.length) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  child: Center(
                                    child: _isLoadingMore
                                        ? const CircularProgressIndicator()
                                        : OutlinedButton.icon(
                                            key: const ValueKey(
                                              'load-more-products',
                                            ),
                                            onPressed: _loadMore,
                                            icon: const Icon(
                                              Icons.arrow_downward,
                                            ),
                                            label: Text(
                                              context.l10n.inventoryLoadMore,
                                            ),
                                          ),
                                  ),
                                );
                              }
                              return _ProductTile(
                                product: displayItems[index],
                                cachedStockLabel: cachedStockLabel,
                                onTap: canWriteCatalog
                                    ? () => _openProductForm(
                                        context,
                                        product: displayItems[index],
                                      )
                                    : null,
                                onAddStock: canAdjustStock
                                    ? () => _openStockEntry(
                                        context,
                                        displayItems[index],
                                      )
                                    : null,
                                onHistory: () => showStockLedgerSheet(
                                  context: context,
                                  product: displayItems[index],
                                ),
                              );
                            },
                          ),
                  );
                },
                error: (error, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_off,
                          size: 48,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          error is AppException
                              ? userMessageFor(context.l10n, error)
                              : context.l10n.inventoryLoadFailed,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: () =>
                              ref.refresh(inventoryProductsProvider(_query)),
                          child: Text(context.l10n.inventoryRetry),
                        ),
                      ],
                    ),
                  ),
                ),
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
    final barcode = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            BarcodeCapturePage(title: context.l10n.inventoryScanProduct),
      ),
    );
    if (!mounted || barcode == null) return;
    await _resolveBarcode(barcode);
  }

  Future<void> _resolveBarcode(String barcode, {bool isRetry = false}) async {
    try {
      final resolution = await ref
          .read(productRepositoryProvider)
          .resolveBarcode(barcode);
      if (!mounted) return;

      switch (resolution) {
        case StoreAssignmentResolution(:final product, :final sellingOptionId):
          if (sellingOptionId == null) {
            await _openStockEntry(context, product);
          } else {
            final option = product.sellingOptions
                .where((opt) => opt.id == sellingOptionId)
                .firstOrNull;
            if (option != null &&
                option.isActive &&
                option.kind == SellingOptionKind.fixed) {
              await _openStockEntry(
                context,
                product,
                preselectedSellingOptionId: sellingOptionId,
              );
            } else {
              ref.invalidate(inventoryProductsProvider);
              if (!isRetry) {
                await _resolveBarcode(barcode, isRetry: true);
                return;
              }
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(context.l10n.inventoryPackUnavailable),
                  ),
                );
            }
          }
        case InactiveProductResolution(:final product):
          // Never restores silently: show the product and ask first.
          final restored = await confirmAndRestoreProduct(
            context: context,
            ref: ref,
            product: product,
          );
          if (restored != null && mounted) {
            await _openStockEntry(context, restored);
          }
        case InactiveOptionResolution(:final product):
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(content: Text(context.l10n.inventoryPackNotSold)),
            );
          await _openProductForm(context, product: product);
        case CatalogSuggestionResolution(:final suggestion):
          await Navigator.of(context).push<Product>(
            MaterialPageRoute(
              builder: (_) => ProductFormPage(
                initialBarcode: barcode,
                suggestion: suggestion,
              ),
            ),
          );
        case UnknownBarcodeResolution():
          await Navigator.of(context).push<Product>(
            MaterialPageRoute(
              builder: (_) => ProductFormPage(initialBarcode: barcode),
            ),
          );
      }
    } on AppException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userMessageFor(context.l10n, error)),
          action: SnackBarAction(
            label: context.l10n.inventoryRetry,
            onPressed: () => _resolveBarcode(barcode),
          ),
        ),
      );
    }
  }

  Future<void> _openStockEntry(
    BuildContext context,
    Product product, {
    String? preselectedSellingOptionId,
  }) async {
    await Navigator.of(context).push<Product>(
      MaterialPageRoute(
        builder: (_) => ReceiveStockPage(
          product: product,
          preselectedSellingOptionId: preselectedSellingOptionId,
        ),
      ),
    );
  }
}

class _EmptyInventory extends StatelessWidget {
  const _EmptyInventory({required this.query, required this.canAddProducts});

  /// The trimmed search text; empty when nothing is being searched.
  final String query;
  final bool canAddProducts;

  @override
  Widget build(BuildContext context) {
    final searching = query.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              searching ? Icons.search_off : Icons.inventory_2_outlined,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              searching
                  ? context.l10n.inventoryNoMatch(query)
                  : context.l10n.inventoryNoProducts,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              searching
                  ? context.l10n.inventoryCheckSpelling
                  : canAddProducts
                  ? context.l10n.inventoryAddFirst
                  : context.l10n.inventoryEmptyReadOnly,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    this.onTap,
    this.onAddStock,
    required this.onHistory,
    this.cachedStockLabel,
  });

  final Product product;
  final VoidCallback? onTap;
  final VoidCallback? onAddStock;
  final VoidCallback onHistory;

  /// Set while offline: the stock figure is a cached estimate, not live.
  final String? cachedStockLabel;

  @override
  Widget build(BuildContext context) {
    final imagePath = product.imagePath;
    final localOrIcon = imagePath != null && File(imagePath).existsSync()
        ? ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(
              File(imagePath),
              width: 48,
              height: 48,
              fit: BoxFit.cover,
            ),
          )
        : const CircleAvatar(child: Icon(Icons.inventory_2_outlined));
    final primaryImageId = product.primaryImageId;
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: primaryImageId == null
            ? localOrIcon
            : ProductThumbnail(
                productId: product.id,
                imageId: primaryImageId,
                fallback: localOrIcon,
              ),
        title: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        // Low stock reads as words beside the quantity, not as one more icon
        // competing with the row's actions for width.
        isThreeLine: product.isLowStock,
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${formatBaseQuantity(product.baseUnit, product.stockBaseQuantity, l10n: context.l10n)}'
              ' • ${Money.fromPaise(product.defaultSellingPricePaise).format()}',
              style: product.stockBaseQuantity < 0
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
            ),
            if (product.isLowStock)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      context.l10n.inventoryLowStock,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ),
              ),
            if (cachedStockLabel case final label?)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  label,
                  key: ValueKey('cached-stock-${product.id}'),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: ValueKey('ledger-${product.id}'),
              tooltip: context.l10n.inventoryStockHistoryTooltip,
              onPressed: onHistory,
              icon: const Icon(Icons.history),
            ),
            if (onAddStock != null)
              IconButton(
                key: ValueKey('add-stock-${product.id}'),
                tooltip: context.l10n.inventoryAddCorrectStockTooltip,
                onPressed: onAddStock,
                icon: const Icon(Icons.add_box_outlined),
              ),
          ],
        ),
      ),
    );
  }
}
