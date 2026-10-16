import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/application/checkout_controller.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/sale_decision.dart';
import 'package:unknown/features/billing/presentation/checkout/checkout_sheet.dart';
import 'package:unknown/features/billing/presentation/quantity_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/all_bills_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/bill_cart.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_action_bar.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_header.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_scanner_configuration.dart';
import 'package:unknown/features/billing/presentation/workspace/billing_scanner_panel.dart';
import 'package:unknown/features/billing/presentation/workspace/product_search_sheet.dart';
import 'package:unknown/features/billing/presentation/workspace/suggestion_chips.dart';
import 'package:unknown/features/suggestions/application/suggestion_controller.dart';
import 'package:unknown/features/suggestions/application/suggestion_providers.dart';
import 'package:unknown/features/suggestions/domain/product_suggestion.dart';
import 'package:unknown/features/billing/presentation/workspace/recent_bill_bar.dart';
import 'package:unknown/features/billing/presentation/workspace/unknown_barcode_sheet.dart';
import 'package:unknown/features/inventory/domain/barcode_resolution.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/inventory/presentation/product_form_page.dart';
import 'package:unknown/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:uuid/uuid.dart';

export 'package:unknown/features/billing/presentation/workspace/billing_action_bar.dart'
    show completeBillButtonKey, searchBillingProductKey;
export 'package:unknown/features/billing/presentation/workspace/billing_scanner_panel.dart'
    show resumeScanningButtonKey, reviewBillButtonKey, scannerStatusBadgeKey;
export 'package:unknown/features/billing/presentation/workspace/product_search_sheet.dart'
    show billingProductSearchInputKey;
export 'package:unknown/features/billing/presentation/workspace/unknown_barcode_sheet.dart'
    show
        unknownBarcodeAskOwnerKey,
        unknownBarcodeAssignKey,
        unknownBarcodeCreateKey,
        unknownBarcodeRetryKey,
        unknownBarcodeSearchKey;
export 'package:unknown/features/billing/presentation/workspace/billing_header.dart'
    show billingOverflowMenuKey, cancelBillButtonKey;
export 'package:unknown/features/billing/presentation/workspace/recent_bill_bar.dart'
    show allBillsButtonKey, createDraftButtonKey;

const billingProductSearchInputKey = ValueKey('billing-product-search-input');

typedef BillingScannerBuilder = Widget Function(
  MobileScannerController controller,
  bool analysisEnabled,
  ValueChanged<String> onDetected,
);

final billingScannerBuilderProvider = Provider<BillingScannerBuilder>((ref) {
  return (controller, analysisEnabled, onDetected) => BarcodeScannerView(
    controller: controller,
    analysisEnabled: analysisEnabled,
    onDetected: onDetected,
    compact: true,
    enableFeedback: true,
  );
});

typedef BillingScannerControllerFactory = MobileScannerController Function({
  bool autoZoom,
});

final billingScannerControllerFactoryProvider =
    Provider<BillingScannerControllerFactory>((ref) {
      return createBillingScannerController;
    });

class BillingPage extends ConsumerStatefulWidget {
  const BillingPage({
    super.key,
    this.onPay,
    this.onNavigateWorkspace,
    this.controllerFactory,
  });

  final VoidCallback? onPay;
  final ValueChanged<String>? onNavigateWorkspace;
  final BillingScannerControllerFactory? controllerFactory;

  @override
  ConsumerState<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends ConsumerState<BillingPage>
    with WidgetsBindingObserver {
  late final MobileScannerController _scannerController;
  var _searching = false;
  var _promptingQuantity = false;
  String? _suggestionBillId;
  final Set<Route<dynamic>> _transientRoutes = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final BillingScannerControllerFactory factory =
        widget.controllerFactory ??
        ref.read(billingScannerControllerFactoryProvider);
    _scannerController = factory();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(billingWorkspaceControllerProvider.notifier).loadInitial();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_scannerController.value.torchState == TorchState.on) {
      unawaited(_scannerController.toggleTorch());
    }
    _scannerController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      controller.pauseScanner(ScannerPauseReason.backgrounded);
      // Dismiss any open temporary sheets to prevent stale UI on resume
      _dismissTransientRoutes();
    } else if (state == AppLifecycleState.resumed) {
      controller.resumeScanner(ScannerPauseReason.backgrounded);
      controller.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(selectedStoreIdProvider, (prev, next) {
      if (prev != next) {
        // Dismiss any open sheets before loading new store data
        _dismissTransientRoutes();
        ref.read(billingWorkspaceControllerProvider.notifier).loadInitial();
      }
    });

    ref.listen(billingWorkspaceControllerProvider, (prev, next) {
      if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showMessage(next.errorMessage!);
      }
    });

    // Chips belong to the bill they were made for; clear them on a switch.
    ref.listen(
      billingWorkspaceControllerProvider.select(
        (s) => (s.activeBill ?? s.drafts.firstOrNull)?.id,
      ),
      (prev, next) {
        if (prev != next && _suggestionBillId != null) _clearSuggestions();
      },
    );

    final state = ref.watch(billingWorkspaceControllerProvider);
    final sessionState = ref.watch(sessionControllerProvider);
    final currentStore = sessionState is SessionReady
        ? sessionState.selectedStore
        : null;

    final canCreate = currentStore?.can('billing.create') ?? false;
    final canUpdate = currentStore?.can('billing.update') ?? false;
    final canComplete = currentStore?.can('billing.complete') ?? false;
    final active = state.activeBill ?? state.drafts.firstOrNull;

    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The camera area yields to the cart and pay actions on short
          // screens: a quarter of the height, never above its normal size.
          final scannerHeight = (constraints.maxHeight * 0.25).clamp(
            120.0,
            defaultScannerPanelHeight,
          );
          return _buildWorkspace(
            context,
            state: state,
            sessionState: sessionState,
            currentStore: currentStore,
            active: active,
            canCreate: canCreate,
            canUpdate: canUpdate,
            canComplete: canComplete,
            scannerHeight: scannerHeight,
          );
        },
      ),
    );
  }

  Widget _buildWorkspace(
    BuildContext context, {
    required BillingWorkspaceState state,
    required SessionState sessionState,
    required StoreMembershipSummary? currentStore,
    required Bill? active,
    required bool canCreate,
    required bool canUpdate,
    required bool canComplete,
    required double scannerHeight,
  }) {
    final suggestionsOn = ref.watch(suggestionsEnabledProvider);
    final suggestionState = suggestionsOn
        ? ref.watch(suggestionControllerProvider)
        : const SuggestionState();
    return Column(
      children: [
        if (currentStore != null)
          BillingHeader(
            selectedStore: currentStore,
            activeBill: active,
            hasMultipleStores:
                sessionState is SessionReady &&
                sessionState.allStores.length > 1,
            onRenameBill: (name) => active != null && canUpdate
                ? ref
                      .read(billingWorkspaceControllerProvider.notifier)
                      .renameActiveBill(name)
                : null,
            onCancelBill: () =>
                active != null ? _showCancelDialog(active) : null,
            onNavigateWorkspace: widget.onNavigateWorkspace,
            onSwitchStore: () => _showSwitchStoreDialog(sessionState),
            onSignOut: () =>
                ref.read(sessionControllerProvider.notifier).signOut(),
          ),
        if (state.isLoading && state.drafts.isEmpty)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (state.drafts.isEmpty)
          Expanded(child: _buildEmptyState(canCreate: canCreate))
        else ...[
          if (active != null)
            BillingScannerPanel(
              activeBill: active,
              status: state.scannerStatus,
              drawerState: state.drawerState,
              isCollapsed: state.drawerState == BillingDrawerState.expanded,
              height: scannerHeight,
              isPaused:
                  !canUpdate ||
                  _searching ||
                  _promptingQuantity ||
                  state.isScannerPaused,
              confirmation: state.scanConfirmation,
              scannerBuilder: (onScan) {
                final builder = ref.watch(billingScannerBuilderProvider);
                final analysisEnabled =
                    canUpdate &&
                    !_searching &&
                    !_promptingQuantity &&
                    !state.isScannerPaused &&
                    state.scannerStatus == ScannerStatus.ready;
                return builder(_scannerController, analysisEnabled, onScan);
              },
              showSuggest: suggestionsOn,
              onSuggest:
                  suggestionsOn &&
                      canUpdate &&
                      state.scannerStatus == ScannerStatus.ready &&
                      !_searching &&
                      !_promptingQuantity &&
                      suggestionState.status != SuggestionStatus.working
                  ? () => _suggest(active)
                  : null,
              onScan: (barcode) =>
                  canUpdate ? _handleScan(active, barcode) : null,
              onToggleCollapse: () {
                final notifier = ref.read(
                  billingWorkspaceControllerProvider.notifier,
                );
                if (state.drawerState == BillingDrawerState.expanded) {
                  notifier.finishBillReviewCollapse();
                } else {
                  notifier.beginBillReview();
                }
              },
              onRetryCamera: () => ref
                  .read(billingWorkspaceControllerProvider.notifier)
                  .resetScanner(),
            ),
          RecentBillBar(
            drafts: state.drafts,
            activeBillId: active?.id,
            onSelectBill: (id) => ref
                .read(billingWorkspaceControllerProvider.notifier)
                .activateBill(id),
            onOpenAllBills: () => _showAllBillsSheet(
              context,
              state,
              active!,
              canCreate: canCreate,
            ),
            onNewBill: canCreate ? _startBill : null,
          ),
          if (state.mutationInFlight)
            const LinearProgressIndicator(minHeight: 2),
          if (active != null) ...[
            if (suggestionsOn &&
                suggestionState.status == SuggestionStatus.ready &&
                _suggestionBillId == active.id)
              SuggestionChips(
                suggestions: suggestionState.suggestions,
                onPick: (s) => _addSuggested(active, s),
                onDismiss: _clearSuggestions,
              ),
            Expanded(
              child: BillCart(
                bill: active,
                isBusy: state.mutationInFlight,
                canEdit: canUpdate,
                highlightedLineId: state.lastAddedLineId,
                stockShortage: state.stockShortage?.billId == active.id
                    ? state.stockShortage?.shortage
                    : null,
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
                onEditQuantity: (line) => _editLine(line),
              ),
            ),
            if (currentStore != null)
              BillingActionBar(
                bill: active,
                canCheckout: canComplete,
                onSearchItem: canUpdate
                    ? () => _searchForProduct(active)
                    : null,
                onPay: () => _handlePay(active),
              ),
          ],
        ],
      ],
    );
  }

  bool get _canCreate {
    final session = ref.read(sessionControllerProvider);
    return session is SessionReady &&
        session.selectedStore.can('billing.create');
  }

  bool get _canUpdate {
    final session = ref.read(sessionControllerProvider);
    return session is SessionReady &&
        session.selectedStore.can('billing.update');
  }

  /// Dismisses every temporary route above this workspace without relying on
  /// a counter that can drift when routes are nested or dismissed externally.
  void _dismissTransientRoutes() {
    if (!mounted) return;
    for (final route in _transientRoutes.toList().reversed) {
      final navigator = route.navigator;
      if (route.isActive && navigator != null) {
        navigator.removeRoute(route);
      }
    }
    _transientRoutes.clear();
    ref.read(checkoutControllerProvider.notifier).close();
    _searching = false;
    _promptingQuantity = false;
    ref
        .read(billingWorkspaceControllerProvider.notifier)
        .resumeScanner(ScannerPauseReason.sheetOpen);
  }

  T _trackTransientRoute<T extends Widget>(BuildContext routeContext, T child) {
    _trackTransientRouteContext(routeContext);
    return child;
  }

  void _trackTransientRouteContext(BuildContext routeContext) {
    final route = ModalRoute.of(routeContext);
    if (route != null) {
      _transientRoutes.add(route);
    }
  }

  Future<void> _suggest(Bill bill) async {
    if (!_canUpdate) return;
    final workspace = ref.read(billingWorkspaceControllerProvider.notifier);
    _suggestionBillId = bill.id;
    await ref
        .read(suggestionControllerProvider.notifier)
        .suggest(
          pauseScanner: () =>
              workspace.pauseScanner(ScannerPauseReason.suggestionCapture),
          resumeScanner: () =>
              workspace.resumeScanner(ScannerPauseReason.suggestionCapture),
        );
  }

  void _clearSuggestions() {
    _suggestionBillId = null;
    ref.read(suggestionControllerProvider.notifier).clear();
  }

  Future<void> _addSuggested(Bill bill, ProductSuggestion suggestion) async {
    if (!_canUpdate) return;
    final Product? product;
    try {
      product = await ref
          .read(productRepositoryProvider)
          .getById(suggestion.productId);
    } on Object {
      // Network or server failure: say so and keep the chips so it can be retried.
      if (mounted) _showMessage('Could not add that item');
      return;
    }
    if (!mounted) return;
    _clearSuggestions();
    if (product == null || !product.isActive) return;
    await _addProductFromSearch(bill, product);
  }

  Future<void> _startBill() async {
    if (!_canCreate) return;
    try {
      final bill = await ref
          .read(billingWorkspaceControllerProvider.notifier)
          .createOrReuseEmptyDraft();
      if (mounted) {
        _showMessage('Scanning into Bill #${bill.number}');
      }
    } catch (_) {
      // Handled and displayed via controller error state
    }
  }

  Widget _buildEmptyState({required bool canCreate}) {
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
            onPressed: canCreate ? _startBill : null,
            icon: const Icon(Icons.add),
            label: const Text('Start a bill'),
          ),
        ],
      ),
    );
  }

  void _decrementLine(BillLine line) {
    if (!_canUpdate) return;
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
    if (!_canUpdate) return;
    if (_suggestionBillId != null) _clearSuggestions();
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    final resolution = await controller.acceptDetection(barcode);
    if (!mounted) return;

    if (resolution is ScanResolutionNotFound) {
      _showMessage('Product not found');
      _showUnknownBarcodeSheet(barcode, bill);
    } else if (resolution is ScanResolutionSuggestion) {
      _showMessage('Catalog suggestion');
      _showUnknownBarcodeSheet(
        barcode,
        bill,
        suggestion: resolution.suggestion,
      );
    } else if (resolution is ScanResolutionNeedsQuantity) {
      setState(() => _promptingQuantity = true);
      controller.pauseScanner(ScannerPauseReason.sheetOpen);
      try {
        final selection = await showQuantitySheet(
          context: context,
          product: resolution.product,
          preselected: resolution.preselected,
          billNumber: bill.number,
          onRouteBuilt: _trackTransientRouteContext,
        );
        if (selection != null) {
          await controller.addResolvedProduct(
            session: resolution.session,
            product: resolution.product,
            sellingOption: selection.sellingOption,
            baseQuantity: selection.baseQuantity,
          );
          HapticFeedback.mediumImpact();
          SystemSound.play(SystemSoundType.click);
        }
      } finally {
        controller.resumeScanner(ScannerPauseReason.sheetOpen);
        if (mounted) setState(() => _promptingQuantity = false);
      }
    } else if (resolution is ScanResolutionSuccess) {
      HapticFeedback.mediumImpact();
      SystemSound.play(SystemSoundType.click);
    } else if (resolution is ScanResolutionRejected) {
      _showMessage(resolution.reason);
    }
  }

  void _showUnknownBarcodeSheet(
    String barcode,
    Bill bill, {
    CatalogSuggestion? suggestion,
  }) {
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    controller.pauseScanner(ScannerPauseReason.sheetOpen);

    final sessionState = ref.read(sessionControllerProvider);
    final canWriteCatalog =
        sessionState is SessionReady &&
        sessionState.selectedStore.can('catalog.write');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (routeContext) => _trackTransientRoute(
        routeContext,
        UnknownBarcodeSheet(
          barcode: barcode,
          hasCatalogWrite: canWriteCatalog,
          suggestion: suggestion,
          onCreateProduct: () async {
            final created = await Navigator.of(context).push<Product>(
              MaterialPageRoute(
                builder: (routeContext) => _trackTransientRoute(
                  routeContext,
                  ProductFormPage(
                    initialBarcode: barcode,
                    suggestion: suggestion,
                  ),
                ),
              ),
            );
            if (created != null && mounted) {
              await _addProductFromSearch(bill, created);
            }
          },
          onAssignBarcode: () async {
            final selected = await showModalBottomSheet<Product>(
              context: context,
              isScrollControlled: true,
              builder: (routeContext) => _trackTransientRoute(
                routeContext,
                const ProductSearchSheet(),
              ),
            );
            if (selected != null && mounted) {
              final updated = await Navigator.of(context).push<Product>(
                MaterialPageRoute(
                  builder: (routeContext) => _trackTransientRoute(
                    routeContext,
                    ProductFormPage(product: selected, initialBarcode: barcode),
                  ),
                ),
              );
              if (updated != null && mounted) {
                await _addProductFromSearch(bill, updated);
              }
            }
          },
          onSearchItem: () => _searchForProduct(bill),
          onScanAgain: () {
            ref
                .read(billingWorkspaceControllerProvider.notifier)
                .resetScanner();
          },
        ),
      ),
    ).whenComplete(() {
      controller.resumeScanner(ScannerPauseReason.sheetOpen);
    });
  }

  Future<void> _searchForProduct(Bill bill) async {
    if (!_canUpdate) return;
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    setState(() => _searching = true);
    controller.pauseScanner(ScannerPauseReason.sheetOpen);
    try {
      final product = await showModalBottomSheet<Product>(
        context: context,
        isScrollControlled: true,
        builder: (routeContext) =>
            _trackTransientRoute(routeContext, const ProductSearchSheet()),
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
    if (!_canUpdate) return;
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    final decision = decideSale(product);

    switch (decision) {
      case DirectAdd(:final option, :final baseQuantity):
        final session = ScanSession(
          id: const Uuid().v4(),
          billId: bill.id,
          billVersion: bill.version,
          barcode: product.barcode ?? '',
          detectedAt: DateTime.now().toUtc(),
          generation: ref.read(billingWorkspaceControllerProvider).generation,
          storeId: ref.read(billingWorkspaceControllerProvider).storeId,
        );
        await controller.addResolvedProduct(
          session: session,
          product: product,
          sellingOption: option,
          baseQuantity: baseQuantity,
        );
        HapticFeedback.mediumImpact();
        SystemSound.play(SystemSoundType.click);

      case NeedsSheet(:final preselected):
        setState(() => _promptingQuantity = true);
        controller.pauseScanner(ScannerPauseReason.sheetOpen);
        try {
          final selection = await showQuantitySheet(
            context: context,
            product: product,
            preselected: preselected,
            billNumber: bill.number,
            onRouteBuilt: _trackTransientRouteContext,
          );
          if (selection != null) {
            final session = ScanSession(
              id: const Uuid().v4(),
              billId: bill.id,
              billVersion: bill.version,
              barcode: product.barcode ?? '',
              detectedAt: DateTime.now().toUtc(),
              generation: ref
                  .read(billingWorkspaceControllerProvider)
                  .generation,
              storeId: ref.read(billingWorkspaceControllerProvider).storeId,
            );
            await controller.addResolvedProduct(
              session: session,
              product: product,
              sellingOption: selection.sellingOption,
              baseQuantity: selection.baseQuantity,
            );
            HapticFeedback.mediumImpact();
            SystemSound.play(SystemSoundType.click);
          }
        } finally {
          controller.resumeScanner(ScannerPauseReason.sheetOpen);
          if (mounted) setState(() => _promptingQuantity = false);
        }

      case NoActiveOption():
        _showMessage('Product has no active selling options');

      case InvalidScannedOption():
        _showMessage('Invalid selling option');
    }
  }

  Future<void> _editLine(BillLine line) async {
    if (!_canUpdate) return;
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    final bill = ref.read(billingWorkspaceControllerProvider).activeBill;
    if (bill == null) return;

    final product = await ref
        .read(productRepositoryProvider)
        .getById(line.productId);
    if (!mounted) return;
    if (product == null) {
      _showMessage('This product is no longer available');
      return;
    }
    if (ref.read(billingWorkspaceControllerProvider).activeBill?.id !=
        bill.id) {
      return;
    }

    // Reinterpret the line's number only against its own still-active option.
    final current = product.activeSellingOptions
        .where((o) => o.id == line.sellingOptionId)
        .firstOrNull;

    // An inactive product's line may still change quantity, but only on the
    // option it already uses; it can neither move to another way to sell nor be
    // reinterpreted against an option that is switched off.
    if (!product.isActive && current == null) {
      _showMessage(
        'This product is not currently active. Restore it from Inventory '
        'to change this line.',
      );
      return;
    }

    setState(() => _promptingQuantity = true);
    controller.pauseScanner(ScannerPauseReason.sheetOpen);
    try {
      final selection = await showQuantitySheet(
        context: context,
        product: product,
        billNumber: bill.number,
        preselected: current,
        initialBaseQuantity: current == null ? null : line.baseQuantity,
        allowOptionChange: product.isActive,
        intent: QuantitySheetIntent.edit,
        onRouteBuilt: _trackTransientRouteContext,
      );
      if (selection == null || !mounted) return;
      if (ref.read(billingWorkspaceControllerProvider).activeBill?.id !=
          bill.id) {
        return;
      }
      await controller.updateActiveBillLineQuantity(
        line.id,
        selection.baseQuantity,
        sellingOptionId: selection.sellingOption.id == line.sellingOptionId
            ? null
            : selection.sellingOption.id,
      );
    } finally {
      controller.resumeScanner(ScannerPauseReason.sheetOpen);
      if (mounted) setState(() => _promptingQuantity = false);
    }
  }

  Future<void> _showCancelDialog(Bill bill) async {
    final count = bill.lines.length;
    final countLabel = '$count ${count == 1 ? 'item' : 'items'}';
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => _trackTransientRoute(
        dialogCtx,
        AlertDialog(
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
      ),
    );
  }

  void _showAllBillsSheet(
    BuildContext context,
    BillingWorkspaceState state,
    Bill active, {
    required bool canCreate,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (routeContext) => _trackTransientRoute(
        routeContext,
        AllBillsSheet(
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
          onNewBill: canCreate ? _startBill : null,
        ),
      ),
    );
  }

  void _showSwitchStoreDialog(SessionState sessionState) {
    if (sessionState is! SessionReady || sessionState.allStores.length <= 1) {
      return;
    }
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => _trackTransientRoute(
        dialogCtx,
        AlertDialog(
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
      ),
    );
  }

  Future<void> _handlePay(Bill bill) async {
    if (widget.onPay != null) {
      widget.onPay!();
      return;
    }
    final workspaceController = ref.read(
      billingWorkspaceControllerProvider.notifier,
    );
    workspaceController.pauseScanner(ScannerPauseReason.sheetOpen);
    try {
      await ref.read(checkoutControllerProvider.notifier).open(bill);
      if (!mounted) return;
      final shortage = await showCheckoutSheet(
        context: context,
        onRouteBuilt: _trackTransientRouteContext,
      );
      if (!mounted) return;
      if (shortage != null) {
        ref.read(checkoutControllerProvider.notifier).close();
        workspaceController.applyStockShortage(shortage);
        return;
      }
      final checkoutState = ref.read(checkoutControllerProvider);
      if (checkoutState.status == CheckoutStatus.closed &&
          checkoutState.errorMessage != null) {
        _showMessage(checkoutState.errorMessage!);
        await workspaceController.refresh();
      }
    } finally {
      workspaceController.resumeScanner(ScannerPauseReason.sheetOpen);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
