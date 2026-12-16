import 'dart:async';

import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:maneeo/features/billing/presentation/bill_labels.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/config/feature_flags.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/billing/application/billing_workspace_controller.dart';
import 'package:maneeo/features/billing/application/billing_workspace_state.dart';
import 'package:maneeo/features/billing/application/checkout_controller.dart';
import 'package:maneeo/features/billing/application/checkout_state.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/bill_shortage.dart';
import 'package:maneeo/features/billing/domain/sale_decision.dart';
import 'package:maneeo/features/billing/presentation/checkout/checkout_sheet.dart';
import 'package:maneeo/features/billing/presentation/quantity_sheet.dart';
import 'package:maneeo/features/billing/presentation/workspace/all_bills_sheet.dart';
import 'package:maneeo/features/billing/presentation/workspace/bill_cart.dart';
import 'package:maneeo/features/billing/presentation/workspace/billing_action_bar.dart';
import 'package:maneeo/features/billing/presentation/workspace/billing_bill_drawer.dart';
import 'package:maneeo/features/billing/presentation/workspace/billing_header.dart';
import 'package:maneeo/features/billing/presentation/workspace/billing_scanner_configuration.dart';
import 'package:maneeo/features/billing/presentation/workspace/billing_scanner_panel.dart';
import 'package:maneeo/features/billing/presentation/workspace/camera_first_billing_workspace.dart';
import 'package:maneeo/features/billing/presentation/workspace/draft_sync_status.dart';
import 'package:maneeo/features/billing/presentation/workspace/pay_shortage_sheet.dart';
import 'package:maneeo/features/billing/presentation/workspace/product_search_sheet.dart';
import 'package:maneeo/features/billing/presentation/workspace/suggestion_chips.dart';
import 'package:maneeo/features/suggestions/application/suggestion_controller.dart';
import 'package:maneeo/features/suggestions/application/suggestion_providers.dart';
import 'package:maneeo/features/suggestions/domain/product_suggestion.dart';
import 'package:maneeo/features/offline/application/offline_providers.dart';
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:maneeo/features/billing/domain/reserved_stock.dart';
import 'package:maneeo/features/sync/application/sync_controller.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';
import 'package:maneeo/features/billing/presentation/workspace/recent_bill_bar.dart';
import 'package:maneeo/features/billing/presentation/workspace/unknown_barcode_sheet.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/inventory/presentation/product_form_page.dart';
import 'package:maneeo/features/scanner/application/camera_failure.dart';
import 'package:maneeo/features/scanner/application/camera_lifecycle_coordinator.dart';
import 'package:maneeo/features/scanner/application/indian_retail_barcode_policy.dart';
import 'package:maneeo/features/scanner/application/scan_intake_coordinator.dart';
import 'package:maneeo/features/scanner/application/single_camera_controller.dart';
import 'package:maneeo/features/scanner/presentation/barcode_scanner_view.dart';
import 'package:maneeo/features/scanner/presentation/camera_disclosure_gate.dart';
import 'package:maneeo/features/scanner/presentation/single_camera_scanner.dart';
import 'package:uuid/uuid.dart';

export 'package:maneeo/features/billing/presentation/workspace/billing_action_bar.dart'
    show completeBillButtonKey, searchBillingProductKey;
export 'package:maneeo/features/billing/presentation/workspace/billing_scanner_panel.dart'
    show resumeScanningButtonKey, reviewBillButtonKey, scannerStatusBadgeKey;
export 'package:maneeo/features/billing/presentation/workspace/product_search_sheet.dart'
    show billingProductSearchInputKey;
export 'package:maneeo/features/billing/presentation/workspace/unknown_barcode_sheet.dart'
    show
        unknownBarcodeAskOwnerKey,
        unknownBarcodeAssignKey,
        unknownBarcodeCreateKey,
        unknownBarcodeRetryKey,
        unknownBarcodeSearchKey;
export 'package:maneeo/features/billing/presentation/workspace/billing_header.dart'
    show billingOverflowMenuKey, cancelBillButtonKey;
export 'package:maneeo/features/billing/presentation/workspace/recent_bill_bar.dart'
    show allBillsButtonKey, createDraftButtonKey;
export 'package:maneeo/features/billing/presentation/workspace/pay_shortage_sheet.dart'
    show payShortageContinueKey, payShortageFixKey, payShortageSheetKey;

const billingProductSearchInputKey = ValueKey('billing-product-search-input');
const billingCameraFailureKey = ValueKey('billing-camera-failure');
const billingCameraFailureActionKey = ValueKey('billing-camera-failure-action');

/// Stock and order-committed stock for the products on a bill, keyed by the
/// comma-joined sorted product ids. Re-reads when sync lands new stock.
final billStockLevelsProvider = FutureProvider.autoDispose
    .family<Map<String, ProductStockLevel>, String>((ref, productIds) async {
      ref.watch(syncControllerProvider);
      final reader = ref.watch(billingCatalogReaderProvider);
      final levels = <String, ProductStockLevel>{};
      for (final id in productIds.split(',').where((id) => id.isNotEmpty)) {
        final product = await reader.getById(id);
        if (product != null && product.committedBaseQuantity > 0) {
          levels[id] = ProductStockLevel(
            stock: product.stockBaseQuantity,
            committed: product.committedBaseQuantity,
          );
        }
      }
      return levels;
    });

typedef CameraSettingsOpener = Future<void> Function();

/// Opens the platform settings screen. Tests override this seam.
final cameraSettingsOpenerProvider = Provider<CameraSettingsOpener>(
  (ref) => AppSettings.openAppSettings,
);

typedef BillingScannerBuilder = Widget Function(
  MobileScannerController controller,
  bool analysisEnabled,
  AsyncBarcodeHandler onDetected,
);

final billingScannerBuilderProvider = Provider<BillingScannerBuilder>((ref) {
  return (controller, analysisEnabled, onDetected) => BarcodeScannerView(
    controller: controller,
    analysisEnabled: analysisEnabled,
    acceptsBarcode: acceptsIndianRetailBarcode,
    onDetected: onDetected,
    cameraFirst: true,
    enableFeedback: false,
    onPermissionDenied: () {
      ref
          .read(billingWorkspaceControllerProvider.notifier)
          .reportCameraFailure(
            const CameraFailure(CameraFailureKind.permissionDenied),
          );
    },
  );
});

typedef BillingSingleCameraScannerBuilder = Widget Function(
  SingleCameraController controller,
  bool analysisEnabled,
  AsyncBarcodeHandler onDetected,
  ValueChanged<StillGrabber> onObjectSteady,
  CameraFailureSink onCameraFailure,
);

/// The single-camera scanner, used when [autoSuggestEnabledProvider] is on.
final billingSingleCameraScannerBuilderProvider =
    Provider<BillingSingleCameraScannerBuilder>((ref) {
      return (
        controller,
        analysisEnabled,
        onDetected,
        onObjectSteady,
        onCameraFailure,
      ) => SingleCameraScanner(
        controller: controller,
        analysisEnabled: analysisEnabled,
        detectObjects: ref.read(autoSuggestOnObjectSteadyProvider),
        onDetected: onDetected,
        onObjectSteady: onObjectSteady,
        onPermissionDenied: () => onCameraFailure(
          const CameraFailure(CameraFailureKind.permissionDenied),
        ),
        onCameraFailure: onCameraFailure,
      );
    });

/// Whether one camera stream (barcode plus object detection, automatic
/// suggestions) replaces `mobile_scanner` on this screen. Tests override this.
final autoSuggestEnabledProvider = Provider<bool>(
  (ref) => kSingleCameraScannerEnabled,
);

/// Whether a steady object in the single-camera scanner starts a suggestion on
/// its own. Off: suggestions run only when the cashier taps Suggest.
final autoSuggestOnObjectSteadyProvider = Provider<bool>((ref) => false);

typedef BillingScannerControllerFactory = MobileScannerController Function({
  bool autoZoom,
});

final billingScannerControllerFactoryProvider =
    Provider<BillingScannerControllerFactory>((ref) {
      return createBillingScannerController;
    });

/// Builds the lifecycle owner for the externally supplied mobile scanner
/// controller. Tests override this to observe start/stop requests.
typedef BillingCameraLifecycleFactory = CameraLifecycle Function({
  required CameraLifecycleStartAction start,
  required CameraLifecycleAction stop,
  required CameraFailureSink onFailure,
});

final billingCameraLifecycleFactoryProvider =
    Provider<BillingCameraLifecycleFactory>((ref) {
      return ({required start, required stop, required onFailure}) =>
          CameraLifecycleCoordinator(
            start: start,
            stop: stop,
            onFailure: onFailure,
          );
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
  late final CameraLifecycle _cameraLifecycle;
  final _singleCamera = SingleCameraController();
  final FocusNode _scannerPaneFocusNode = FocusNode(
    debugLabel: 'Billing scanner pane',
  );
  var _searching = false;
  var _promptingQuantity = false;
  var _payInFlight = false;
  String? _suggestionBillId;
  ScannerPauseLease? _backgroundPauseLease;
  final Set<Route<dynamic>> _transientRoutes = {};
  var _lifecycleGeneration = 0;
  var _cameraLifecycleGeneration = 0;
  var _resumeRefreshCompleted = false;

  /// The external controller starts itself when the scanner widget attaches.
  /// Track the requested state so repeated background events issue one stop.
  var _cameraActiveRequested = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final BillingScannerControllerFactory factory =
        widget.controllerFactory ??
        ref.read(billingScannerControllerFactoryProvider);
    _scannerController = factory();
    _cameraLifecycle = ref.read(billingCameraLifecycleFactoryProvider)(
      start: (_) => _scannerController.start(),
      stop: () => _scannerController.stop(),
      onFailure: _handleCameraFailure,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(billingWorkspaceControllerProvider.notifier).loadInitial();
      // A manifest check on Billing entry renders cached data immediately and
      // coalesces with any startup/resume refresh already in flight.
      ref
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.billingEntry);
      // Synchronize local draft work in the background; cached drafts render
      // immediately and repeated triggers coalesce into one run.
      _triggerDraftSync(DraftSyncReason.billingEntry);
      // Fire-and-forget: hides the model load from the first Suggest tap.
      // Nothing waits on it and it never throws into the page.
      if (mounted && ref.read(suggestionsEnabledProvider)) {
        unawaited(
          ref.read(imageEmbedderProvider).warmUp().catchError((Object _) {}),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraLifecycleGeneration++;
    unawaited(_cameraLifecycle.dispose());
    _backgroundPauseLease?.release();
    _backgroundPauseLease = null;
    _scannerPaneFocusNode.dispose();
    _singleCamera.dispose();
    final controller = _scannerController;
    if (controller.value.torchState == TorchState.on) {
      unawaited(
        controller.toggleTorch().catchError((_) {}).whenComplete(() {
          controller.dispose();
        }),
      );
    } else {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _cameraLifecycleGeneration++;
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundPauseLease ??= controller.pauseScanner(
        ScannerPauseReason.backgrounded,
      );
      _resumeRefreshCompleted = false;
      _requestCameraInactive();
      // Dismiss any open temporary sheets to prevent stale UI on resume.
      // Invalidate route snapshots first so a removed route cannot restore
      // review mode after the app backgrounds.
      _dismissTransientRoutes(invalidateRouteSnapshots: true);
    } else if (state == AppLifecycleState.detached) {
      _backgroundPauseLease ??= controller.pauseScanner(
        ScannerPauseReason.backgrounded,
      );
      _cameraActiveRequested = false;
      // Detached is terminal for this page: stop and release the native camera.
      unawaited(_cameraLifecycle.dispose());
      _dismissTransientRoutes(invalidateRouteSnapshots: true);
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_resumeAfterRefresh());
    }
  }

  void _requestCameraInactive() {
    if (!_cameraActiveRequested) return;
    // The single-camera scanner owns its own camera lifecycle and stops itself
    // on background events. Never toggle the unused external controller.
    if (_usesSingleCameraScanner) return;
    _cameraActiveRequested = false;
    unawaited(_cameraLifecycle.setActive(false));
  }

  /// Reloads drafts, then restores the camera for the current lifecycle
  /// generation. Data refresh and camera recovery have independent outcomes:
  /// a failed refresh never strands the background pause lease, while a failed
  /// camera activation keeps both the lease and the recovery surface.
  Future<void> _resumeAfterRefresh() async {
    final generation = _cameraLifecycleGeneration;
    final lease = _backgroundPauseLease;
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    try {
      await controller.refresh();
    } on Object {
      // The refresh outcome never gates camera recovery. Failures still surface
      // through the existing workspace/sync state; the scanner must not stay
      // paused over them.
    }
    if (!mounted || generation != _cameraLifecycleGeneration) return;
    _resumeRefreshCompleted = true;

    // The single-camera scanner owns its native camera, so the page must not
    // drive the unused external controller. It remains mounted behind a denial
    // panel and republishes through its sink (`null` when the camera starts,
    // the typed failure when it cannot).
    if (_usesSingleCameraScanner) {
      // A permission-denied single-camera scanner stays mounted behind the
      // recovery panel and owns its restart. Keep both the typed denial and the
      // background lease until that scanner explicitly reports success.
      final failure = ref
          .read(billingWorkspaceControllerProvider)
          .cameraFailure;
      if (failure?.kind == CameraFailureKind.permissionDenied) return;
    } else if (lease != null || !_cameraActiveRequested) {
      _cameraActiveRequested = true;
      final bool activated;
      try {
        activated = await _cameraLifecycle.setActive(true);
      } on Object {
        _cameraActiveRequested = false;
        return;
      }
      if (!mounted || generation != _cameraLifecycleGeneration) return;
      if (!activated) {
        _cameraActiveRequested = false;
        return;
      }
      // A verified restart is the only thing that clears the denial. A false
      // result or an exception above keeps the Open settings action visible.
      controller.clearCameraFailure();
    }

    // Normal single-camera resume has no active permission failure. A denied
    // scanner keeps this lease until it reports success to
    // _handleCameraFailure(null).
    lease?.release();
    if (identical(_backgroundPauseLease, lease)) {
      _backgroundPauseLease = null;
    }
    _triggerDraftSync(DraftSyncReason.resume);
  }

  void _handleCameraFailure(CameraFailure? failure) {
    if (!mounted) return;
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    if (failure == null) {
      final hadFailure =
          ref.read(billingWorkspaceControllerProvider).cameraFailure != null;
      controller.clearCameraFailure();
      if (_usesSingleCameraScanner) {
        if (_resumeRefreshCompleted) {
          final lease = _backgroundPauseLease;
          lease?.release();
          if (identical(_backgroundPauseLease, lease)) {
            _backgroundPauseLease = null;
          }
        }
        if (hadFailure) _triggerDraftSync(DraftSyncReason.resume);
      }
      if (hadFailure) {
        // The failure surface (and its action) is removed on the next frame;
        // hand focus to the scanner pane instead of leaving it nowhere.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _restoreRouteFocus(null),
        );
      }
    } else {
      // A refused permission is the actionable cause. A restart failure that
      // follows it must not replace the Open settings action the cashier
      // still needs.
      final current = ref
          .read(billingWorkspaceControllerProvider)
          .cameraFailure;
      if (failure.kind == CameraFailureKind.restartFailed &&
          current?.kind == CameraFailureKind.permissionDenied) {
        return;
      }
      controller.reportCameraFailure(failure);
    }
  }

  /// Restores focus after a paused route or camera failure surface closes.
  ///
  /// Focus returns to the control that opened the route when it still exists,
  /// otherwise it falls back to the Billing scanner pane. A route can only hand
  /// focus back while it is the active route, so a different route on top keeps
  /// the cashier's focus.
  void _restoreRouteFocus(FocusNode? returnFocus) {
    _attemptRouteFocusRestore(returnFocus, remainingFrames: 30);
  }

  void _attemptRouteFocusRestore(
    FocusNode? returnFocus, {
    required int remainingFrames,
  }) {
    if (!mounted) return;
    // This route hands focus back only once it is the active route again. The
    // close animation of the surface that just left runs for a few frames, so
    // the check is retried for a bounded number of frames.
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      if (remainingFrames <= 0) return;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _attemptRouteFocusRestore(
          returnFocus,
          remainingFrames: remainingFrames - 1,
        ),
      );
      WidgetsBinding.instance.scheduleFrame();
      return;
    }

    final target = returnFocus;
    if (target != null && target.context != null) {
      target.requestFocus();
      return;
    }
    final pane = _scannerPaneFocusNode;
    if (pane.context != null) pane.requestFocus();
  }

  Future<void> _handleCameraRecovery(CameraFailure failure) async {
    if (failure.opensSettings) {
      try {
        await ref.read(cameraSettingsOpenerProvider)();
      } on Object {
        if (mounted) {
          _showMessage(context.l10n.billingOpenSettingsFailed);
        }
      }
      // Keep the typed denial until the normal resume recovery confirms that
      // the camera can start again.
      return;
    }

    if (_usesSingleCameraScanner) {
      // The single-camera scanner owns its own restart path. Clearing the
      // reported failure remounts it, which starts its camera again; the
      // unused external controller must stay untouched.
      ref
          .read(billingWorkspaceControllerProvider.notifier)
          .clearCameraFailure();
      return;
    }

    final generation = _cameraLifecycleGeneration;
    bool recovered;
    try {
      recovered = await _cameraLifecycle.retry();
      if (!recovered && failure.kind == CameraFailureKind.unavailable) {
        recovered = await _cameraLifecycle.setActive(true);
      }
    } on Object {
      if (mounted && generation == _cameraLifecycleGeneration) {
        _showMessage(context.l10n.billingCameraStartFailed);
      }
      return;
    }
    if (!mounted || generation != _cameraLifecycleGeneration) return;
    if (!recovered) return;

    _cameraActiveRequested = true;
    ref.read(billingWorkspaceControllerProvider.notifier).clearCameraFailure();
    final lease = _backgroundPauseLease;
    lease?.release();
    if (identical(_backgroundPauseLease, lease)) {
      _backgroundPauseLease = null;
    }
    if (lease != null) _triggerDraftSync(DraftSyncReason.resume);
  }

  /// Schedules one coalesced draft synchronization without awaiting it, so the
  /// workspace keeps rendering cached drafts.
  void _triggerDraftSync(DraftSyncReason reason) {
    unawaited(
      ref
          .read(draftSyncControllerProvider.notifier)
          .synchronize(reason: reason)
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  void _handleBackNavigation() {
    final state = ref.read(billingWorkspaceControllerProvider);
    if (state.drawerState == BillingDrawerState.expanded) {
      ref
          .read(billingWorkspaceControllerProvider.notifier)
          .finishBillReviewCollapse();
      return;
    }
    if (widget.onNavigateWorkspace != null) {
      widget.onNavigateWorkspace!('Home');
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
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

    // A connectivity-restored hint only schedules a run; only a server
    // acknowledgement marks work synchronized.
    ref.listen(onlineHintProvider, (prev, next) {
      final isOnline = next.maybeWhen(
        data: (online) => online,
        orElse: () => false,
      );
      final wasOnline =
          prev?.maybeWhen(data: (online) => online, orElse: () => false) ??
          false;
      if (isOnline && !wasOnline) {
        _triggerDraftSync(DraftSyncReason.connectivityRestored);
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

    // Gate first-run Billing on local catalogue readiness. Until the initial
    // catalogue and stock snapshots commit (or an existing cache is present),
    // show loading/retry instead of treating the store as empty. An existing
    // cache remains immediately usable.
    final syncState = ref.watch(syncControllerProvider);
    // Only gate on the very first load: show loading/retry while the initial
    // catalogue + stock snapshots are being fetched and no cache exists yet.
    // An existing cache (isBillingReady) or an idle coordinator (tests, offline
    // with cache) keeps Billing immediately usable.
    if (!syncState.isBillingReady && syncState.isRefreshing) {
      return const _SyncLoadingView();
    }
    if (!syncState.isBillingReady && syncState.requiresRetry) {
      return _SyncRetryView(
        onRetry: () => ref
            .read(syncControllerProvider.notifier)
            .checkAndRefresh(reason: SyncReason.billingEntry),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: Material(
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
    if (state.isLoading && state.drafts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    } else if (state.drafts.isEmpty || active == null) {
      return _buildEmptyState(canCreate: canCreate);
    }

    final stockLevels =
        ref
            .watch(
              billStockLevelsProvider(
                ({
                  for (final line in active.lines) line.productId,
                }.toList()..sort()).join(','),
              ),
            )
            .value ??
        const <String, ProductStockLevel>{};
    final builder = ref.watch(billingScannerBuilderProvider);
    final autoOn =
        ref.watch(suggestionsEnabledProvider) &&
        ref.watch(autoSuggestEnabledProvider);
    // Rebuild the scanner when automatic suggestions are switched on or off.
    ref.watch(autoSuggestOnObjectSteadyProvider);
    final analysisEnabled =
        canUpdate &&
        !_searching &&
        !_promptingQuantity &&
        !state.isScannerPaused;

    final failure = state.cameraFailure;
    final activeScanner = KeyedSubtree(
      key: const ValueKey('billing-scanner-active'),
      child: autoOn
          ? ref.watch(billingSingleCameraScannerBuilderProvider)(
              _singleCamera,
              analysisEnabled,
              (barcode) async {
                if (canUpdate) await _handleScan(active, barcode);
              },
              (grab) => _onObjectSteady(active, grab),
              _handleCameraFailure,
            )
          : builder(_scannerController, analysisEnabled, (barcode) async {
              if (canUpdate) await _handleScan(active, barcode);
            }),
    );
    final failurePanel = failure == null
        ? null
        : _CameraFailurePanel(
            failure: failure,
            onAction: () => _handleCameraRecovery(failure),
          );
    // Keep the rendered scanner mounted across a permission denial so its
    // element identity (and native camera) is preserved while the recovery
    // panel overlays it. The Stack is used in both states so the scanner's
    // ancestry does not change when the panel appears or disappears.
    final Widget scannerSlot = Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: failure != null,
          child: IgnorePointer(ignoring: failure != null, child: activeScanner),
        ),
        ?failurePanel,
      ],
    );

    return ValueListenableBuilder<bool>(
      valueListenable: _singleCamera.torchOn,
      builder: (context, singleCameraTorchOn, _) =>
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _scannerController,
            builder: (context, scannerState, _) {
              final isTorchOn = autoOn
                  ? singleCameraTorchOn
                  : scannerState.torchState == TorchState.on;
              return CameraFirstBillingWorkspace(
                key: cameraFirstWorkspaceKey,
                scannerPaneFocusNode: _scannerPaneFocusNode,
                // The disclosure gates the shared scanner slot, so it covers
                // both scanner implementations and is shown exactly once.
                scanner: CameraDisclosureGate(child: scannerSlot),
                activeBill: active,
                scannerStatus: state.scannerStatus,
                drawerState: state.drawerState,
                confirmation: state.scanConfirmation,
                isTorchOn: isTorchOn,
                onBack: _handleBackNavigation,
                statusStrip: DraftSyncStatusStrip(activeBill: active),
                onToggleTorch: state.isCameraAvailable
                    ? _handleToggleTorch
                    : null,
                onOpenMenu: () {},
                overflowMenu: currentStore == null
                    ? null
                    : PopupMenuButton<String>(
                        key: billingOverflowMenuKey,
                        icon: const Icon(Icons.more_vert, color: Colors.white),
                        tooltip: context.l10n.billingMenuMoreOptions,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onSelected: (value) {
                          switch (value) {
                            case 'rename':
                              _showRenameDialog(active);
                            case 'cancel':
                              _showCancelDialog(active);
                            case 'inventory':
                              widget.onNavigateWorkspace?.call('Inventory');
                            case 'users':
                              widget.onNavigateWorkspace?.call('Users');
                            case 'switch_store':
                              _showSwitchStoreDialog(sessionState);
                            case 'sign_out':
                              ref
                                  .read(sessionControllerProvider.notifier)
                                  .signOut();
                          }
                        },
                        itemBuilder: (context) => [
                          if (canUpdate)
                            PopupMenuItem(
                              value: 'rename',
                              child: Row(
                                children: [
                                  const Icon(Icons.edit_outlined, size: 20),
                                  const SizedBox(width: 12),
                                  Text(context.l10n.billingMenuRenameBill),
                                ],
                              ),
                            ),
                          if (currentStore.can('billing.cancel'))
                            PopupMenuItem(
                              key: cancelBillButtonKey,
                              value: 'cancel',
                              child: Row(
                                children: [
                                  const Icon(Icons.cancel_outlined, size: 20),
                                  const SizedBox(width: 12),
                                  Text(context.l10n.billingMenuCancelBill),
                                ],
                              ),
                            ),
                          if (widget.onNavigateWorkspace != null) ...[
                            const PopupMenuDivider(),
                            PopupMenuItem(
                              value: 'inventory',
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.inventory_2_outlined,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 12),
                                  Text(context.l10n.billingMenuInventory),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'users',
                              child: Row(
                                children: [
                                  const Icon(Icons.people_outline, size: 20),
                                  const SizedBox(width: 12),
                                  Text(context.l10n.billingMenuUsers),
                                ],
                              ),
                            ),
                          ],
                          if (sessionState is SessionReady &&
                              sessionState.allStores.length > 1) ...[
                            const PopupMenuDivider(),
                            PopupMenuItem(
                              value: 'switch_store',
                              child: Row(
                                children: [
                                  const Icon(Icons.store_outlined, size: 20),
                                  const SizedBox(width: 12),
                                  Text(context.l10n.billingMenuSwitchStore),
                                ],
                              ),
                            ),
                          ],
                          const PopupMenuDivider(),
                          PopupMenuItem(
                            value: 'sign_out',
                            child: Row(
                              children: [
                                const Icon(Icons.logout, size: 20),
                                const SizedBox(width: 12),
                                Text(context.l10n.billingMenuSignOut),
                              ],
                            ),
                          ),
                        ],
                      ),
                onSuggest:
                    suggestionsOn &&
                        canUpdate &&
                        state.scannerStatus == ScannerStatus.ready &&
                        !_searching &&
                        !_promptingQuantity &&
                        suggestionState.status != SuggestionStatus.working
                    ? () => _suggest(active)
                    : null,
                showSuggest: suggestionsOn,
                recentBills: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (suggestionsOn &&
                        suggestionState.status == SuggestionStatus.ready &&
                        _suggestionBillId == active.id)
                      SuggestionChips(
                        suggestions: suggestionState.suggestions,
                        onPick: (s) => _addSuggested(active, s),
                        onDismiss: _clearSuggestions,
                      ),
                    RecentBillBar(
                      drafts: state.drafts,
                      activeBillId: active.id,
                      onSelectBill: (id) => ref
                          .read(billingWorkspaceControllerProvider.notifier)
                          .activateBill(id),
                      onOpenAllBills: () => _showAllBillsSheet(
                        context,
                        state,
                        active,
                        canCreate: canCreate,
                      ),
                      onNewBill: canCreate ? _startBill : null,
                    ),
                  ],
                ),
                drawer: BillingBillDrawer(
                  state: state.drawerState,
                  bill: active,
                  collapsedConfirmation: state.lastAddedProductName != null
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_outline,
                                color: AppColors.success,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                context.l10n.billingLastAdded,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              Expanded(
                                child: Text(
                                  state.lastAddedProductName!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                  expandedCart: Column(
                    children: [
                      if (state.mutationInFlight)
                        const LinearProgressIndicator(minHeight: 2),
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
                          stockLevels: stockLevels,
                          stockShortages: [
                            for (final shortage in state.stockShortages)
                              if (shortage.billId == active.id)
                                shortage.shortage,
                          ],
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
                    ],
                  ),
                  actions: currentStore == null
                      ? const SizedBox.shrink()
                      : BillingActionBar(
                          bill: active,
                          canCheckout: canComplete,
                          showSummary: false,
                          onSearchItem: canUpdate
                              ? () => _searchForProduct(active)
                              : null,
                          onPay: () => _handlePay(active),
                        ),
                  onExpandRequested: () => ref
                      .read(billingWorkspaceControllerProvider.notifier)
                      .beginBillReview(),
                  onCollapseRequested: () => ref
                      .read(billingWorkspaceControllerProvider.notifier)
                      .finishBillReviewCollapse(),
                  onCollapseAnimationCompleted: () => ref
                      .read(billingWorkspaceControllerProvider.notifier)
                      .finishBillReviewCollapse(),
                ),
              );
            },
          ),
    );
  }

  Future<void> _handleToggleTorch() async {
    if (!ref.read(billingWorkspaceControllerProvider).isCameraAvailable) return;
    try {
      if (_autoOn) {
        await _singleCamera.toggleTorch();
      } else {
        await _scannerController.toggleTorch();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.billingFlashlightFailed('$e'))),
        );
      }
    }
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
  void _dismissTransientRoutes({bool invalidateRouteSnapshots = false}) {
    if (invalidateRouteSnapshots) _lifecycleGeneration++;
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
    _payInFlight = false;
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    controller.clearPauseReason(ScannerPauseReason.sheetOpen);
    controller.clearPauseReason(ScannerPauseReason.checkoutOpen);
  }

  Future<T?> _runPausedRoute<T>({
    required ScannerPauseReason reason,
    required Future<T?> Function() open,
  }) async {
    final controller = ref.read(billingWorkspaceControllerProvider.notifier);
    final snapshot = _PausedRouteSnapshot(
      drawerState: ref.read(billingWorkspaceControllerProvider).drawerState,
      lifecycleGeneration: _lifecycleGeneration,
      returnFocus: FocusManager.instance.primaryFocus,
    );
    final lease = controller.pauseScanner(reason);
    try {
      return await open();
    } finally {
      lease.release();
      if (mounted && snapshot.lifecycleGeneration == _lifecycleGeneration) {
        if (snapshot.drawerState == BillingDrawerState.expanded) {
          controller.beginBillReview();
        } else {
          controller.finishBillReviewCollapse();
        }
        _restoreRouteFocus(snapshot.returnFocus);
      }
    }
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

  /// Whether the single-camera scanner, rather than [BarcodeScannerView], is
  /// the camera implementation currently rendered. Mirrors the build decision
  /// so lifecycle code never drives the inactive controller.
  bool get _usesSingleCameraScanner =>
      ref.read(suggestionsEnabledProvider) &&
      ref.read(autoSuggestEnabledProvider);

  bool get _autoOn => _usesSingleCameraScanner;

  /// The scanner saw an object with no barcode stay in the aim window. Suggests
  /// without a tap, but only when the cashier is not busy with something else.
  void _onObjectSteady(Bill bill, StillGrabber grab) {
    if (!ref.read(autoSuggestOnObjectSteadyProvider)) return;
    if (!mounted || !_canUpdate || _searching || _promptingQuantity) return;
    final workspace = ref.read(billingWorkspaceControllerProvider);
    if (workspace.scannerStatus != ScannerStatus.ready ||
        workspace.isScannerPaused) {
      debugPrint('SCAN suggestion skipped: scanner ${workspace.scannerStatus}');
      return;
    }
    final suggestions = ref.read(suggestionControllerProvider);
    if (suggestions.status == SuggestionStatus.working ||
        suggestions.status == SuggestionStatus.ready) {
      debugPrint('SCAN suggestion skipped: ${suggestions.status}');
      return;
    }
    _suggestionBillId = bill.id;
    unawaited(
      ref.read(suggestionControllerProvider.notifier).suggestFrom(grab),
    );
  }

  Future<void> _suggest(Bill bill) async {
    if (!_canUpdate) return;
    final workspace = ref.read(billingWorkspaceControllerProvider.notifier);
    _suggestionBillId = bill.id;
    if (_autoOn) {
      // Keep the single camera and its image stream running throughout manual
      // suggestions. The controller's capture guard drops analysis frames
      // while takePicture is active without a CameraX stop/restart boundary.
      await ref
          .read(suggestionControllerProvider.notifier)
          .suggestFrom(_singleCamera.takeStill);
      return;
    }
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
          .read(billingCatalogReaderProvider)
          .getById(suggestion.productId);
    } on Object {
      // Network or server failure: say so and keep the chips so it can be retried.
      if (mounted) _showMessage(context.l10n.billingCouldNotAddItem);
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
        _showMessage(
          context.l10n.billingScanningInto(bill.numberLabelFor(context.l10n)),
        );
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
          Text(context.l10n.billingNoActiveBills),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: createDraftButtonKey,
            onPressed: canCreate ? _startBill : null,
            icon: const Icon(Icons.add),
            label: Text(context.l10n.billingStartBill),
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
      _showMessage(context.l10n.billingProductNotFound);
      _showUnknownBarcodeSheet(barcode, bill);
    } else if (resolution is ScanResolutionSuggestion) {
      _showMessage(context.l10n.billingCatalogSuggestion);
      _showUnknownBarcodeSheet(
        barcode,
        bill,
        suggestion: resolution.suggestion,
      );
    } else if (resolution is ScanResolutionNeedsQuantity) {
      setState(() => _promptingQuantity = true);
      await _runPausedRoute<void>(
        reason: ScannerPauseReason.sheetOpen,
        open: () async {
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
        },
      );
      if (mounted) setState(() => _promptingQuantity = false);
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
    final sessionState = ref.read(sessionControllerProvider);
    final canWriteCatalog =
        sessionState is SessionReady &&
        sessionState.selectedStore.can('catalog.write');

    _runPausedRoute<void>(
      reason: ScannerPauseReason.sheetOpen,
      open: () => showModalBottomSheet<void>(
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
            onAssignBarcode: () => _runPausedRoute<void>(
              reason: ScannerPauseReason.sheetOpen,
              open: () async {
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
                        ProductFormPage(
                          product: selected,
                          initialBarcode: barcode,
                        ),
                      ),
                    ),
                  );
                  if (updated != null && mounted) {
                    await _addProductFromSearch(bill, updated);
                  }
                }
              },
            ),
            onSearchItem: () => _searchForProduct(bill),
            onScanAgain: () {
              ref
                  .read(billingWorkspaceControllerProvider.notifier)
                  .resetScanner();
            },
          ),
        ),
      ),
    );
  }

  Future<void> _searchForProduct(Bill bill) async {
    if (!_canUpdate) return;
    setState(() => _searching = true);
    await _runPausedRoute<void>(
      reason: ScannerPauseReason.sheetOpen,
      open: () async {
        final product = await showModalBottomSheet<Product>(
          context: context,
          isScrollControlled: true,
          builder: (routeContext) =>
              _trackTransientRoute(routeContext, const ProductSearchSheet()),
        );
        if (product != null && mounted) {
          await _addProductFromSearch(bill, product);
        }
      },
    );
    if (mounted) setState(() => _searching = false);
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
        await _runPausedRoute<void>(
          reason: ScannerPauseReason.sheetOpen,
          open: () async {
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
          },
        );
        if (mounted) setState(() => _promptingQuantity = false);

      case NoActiveOption():
        _showMessage(context.l10n.billingNoActiveSellingOptions);

      case InvalidScannedOption():
        _showMessage(context.l10n.billingInvalidSellingOption);
    }
  }

  Future<void> _editLine(BillLine line) async {
    if (!_canUpdate) return;
    final bill = ref.read(billingWorkspaceControllerProvider).activeBill;
    if (bill == null) return;

    final product = await ref
        .read(billingCatalogReaderProvider)
        .getById(line.productId);
    if (!mounted) return;
    if (product == null) {
      _showMessage(context.l10n.billingProductUnavailable);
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
      _showMessage(context.l10n.billingProductInactiveLine);
      return;
    }

    setState(() => _promptingQuantity = true);
    await _runPausedRoute<void>(
      reason: ScannerPauseReason.sheetOpen,
      open: () async {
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
        await ref
            .read(billingWorkspaceControllerProvider.notifier)
            .updateActiveBillLineQuantity(
              line.id,
              selection.baseQuantity,
              sellingOptionId:
                  selection.sellingOption.id == line.sellingOptionId
                  ? null
                  : selection.sellingOption.id,
            );
      },
    );
    if (mounted) setState(() => _promptingQuantity = false);
  }

  void _showRenameDialog(Bill bill) {
    final textController = TextEditingController(text: bill.displayName ?? '');
    _runPausedRoute<void>(
      reason: ScannerPauseReason.sheetOpen,
      open: () => showDialog<void>(
        context: context,
        builder: (dialogCtx) => _trackTransientRoute(
          dialogCtx,
          AlertDialog(
            title: Text(context.l10n.billingMenuRenameBill),
            content: TextField(
              controller: textController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.l10n.billingBillNameLabel,
                hintText: context.l10n.billingBillNameHint,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: Text(context.l10n.billingCancel),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(dialogCtx).pop();
                  final text = textController.text.trim();
                  ref
                      .read(billingWorkspaceControllerProvider.notifier)
                      .renameActiveBill(text.isEmpty ? null : text);
                },
                child: Text(context.l10n.billingSave),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCancelDialog(Bill bill) async {
    final count = bill.lines.length;
    await _runPausedRoute<void>(
      reason: ScannerPauseReason.sheetOpen,
      open: () => showDialog<void>(
        context: context,
        builder: (dialogCtx) => _trackTransientRoute(
          dialogCtx,
          AlertDialog(
            title: Text(context.l10n.billingCancelBillTitle),
            content: Text(
              context.l10n.billingCancelBillBody(
                bill.numberLabelFor(context.l10n),
                count,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: Text(context.l10n.billingKeepBill),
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
                    _showMessage(
                      context.l10n.billingBillCancelled(
                        bill.numberLabelFor(context.l10n),
                      ),
                    );
                  }
                },
                child: Text(context.l10n.billingMenuCancelBill),
              ),
            ],
          ),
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
    _runPausedRoute<void>(
      reason: ScannerPauseReason.sheetOpen,
      open: () => showModalBottomSheet<void>(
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
          title: Text(context.l10n.billingMenuSwitchStore),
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
    if (_payInFlight) return;
    if (widget.onPay != null) {
      widget.onPay!();
      return;
    }
    _payInFlight = true;
    try {
      final workspaceController = ref.read(
        billingWorkspaceControllerProvider.notifier,
      );
      // Push changes still waiting out their pause now, while the cashier is
      // busy in checkout, instead of after Pay.
      ref.read(draftSyncControllerProvider.notifier).sendWaitingChangesNow();
      final stockPolicy = ref.read(currentStockPolicyProvider);
      if (stockPolicy != StockPolicy.allow) {
        List<BillLineShortage> shortages = const [];
        try {
          shortages = await workspaceController.localShortagesForBill(bill);
        } catch (error, stackTrace) {
          debugPrint(
            'Local stock shortage check failed; continuing to checkout: '
            '$error\n$stackTrace',
          );
        }
        if (!mounted) return;
        if (shortages.isNotEmpty) {
          final action = await _runPausedRoute<PayShortageAction>(
            reason: ScannerPauseReason.sheetOpen,
            open: () => showModalBottomSheet<PayShortageAction>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (routeContext) => _trackTransientRoute(
                routeContext,
                PayShortageSheet(shortages: shortages, policy: stockPolicy),
              ),
            ),
          );
          if (!mounted) return;
          if (action == PayShortageAction.fixBill) {
            workspaceController.applyStockShortages(bill.id, [
              for (final shortage in shortages) shortage.toStockShortage(),
            ]);
            workspaceController.beginBillReview();
            return;
          }
          if (action != PayShortageAction.continueAnyway) {
            return;
          }
        }
      }
      var stockRefused = false;
      await _runPausedRoute<void>(
        reason: ScannerPauseReason.checkoutOpen,
        open: () async {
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
            stockRefused = true;
            return;
          }
          final checkoutState = ref.read(checkoutControllerProvider);
          if (checkoutState.status == CheckoutStatus.closed &&
              checkoutState.errorMessage != null) {
            _showMessage(checkoutState.errorMessage!);
            await workspaceController.refresh();
          }
          final wsState = ref.read(billingWorkspaceControllerProvider);
          if (wsState.activeBill == null && wsState.drafts.isEmpty) {
            await workspaceController.createOrReuseEmptyDraft();
          }
        },
      );
      // The shortage banner is in the bill drawer, and the paused route above
      // restores the drawer to how checkout found it (usually collapsed). Open
      // it afterwards, or a refused checkout looks like nothing happened.
      if (stockRefused && mounted) workspaceController.beginBillReview();
    } finally {
      _payInFlight = false;
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _CameraFailurePanel extends StatelessWidget {
  const _CameraFailurePanel({required this.failure, required this.onAction});

  final CameraFailure failure;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: billingCameraFailureKey,
      color: Colors.black,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            // Keep the recovery action below the overlay header and clear of
            // the recent-bill rail and collapsed drawer.
            padding: EdgeInsets.fromLTRB(
              24,
              72,
              24,
              (constraints.maxHeight * 0.36).clamp(120.0, 260.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.no_photography_outlined,
                  color: Colors.white70,
                  size: 40,
                ),
                const SizedBox(height: 10),
                Text(
                  failure.title(context.l10n),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  failure.message(context.l10n),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  key: billingCameraFailureActionKey,
                  onPressed: onAction,
                  icon: Icon(
                    failure.opensSettings
                        ? Icons.settings_outlined
                        : Icons.refresh,
                    size: 16,
                  ),
                  label: Text(failure.actionLabel(context.l10n)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The workspace route state to restore when a paused child route closes.
///
/// A lifecycle dismissal invalidates the generation, so the route's completion
/// cannot expand the bill after the app backgrounds.
final class _PausedRouteSnapshot {
  const _PausedRouteSnapshot({
    required this.drawerState,
    required this.lifecycleGeneration,
    this.returnFocus,
  });

  final BillingDrawerState drawerState;
  final int lifecycleGeneration;

  /// The control that had focus when the route opened, restored on return when
  /// it is still attached.
  final FocusNode? returnFocus;
}

/// Shown while the first catalogue/stock snapshot is still loading.
class _SyncLoadingView extends StatelessWidget {
  const _SyncLoadingView();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

/// Shown when the initial sync failed and no cache is available.
class _SyncRetryView extends StatelessWidget {
  const _SyncRetryView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.l10n.billingStoreDataLoadFailed),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onRetry,
              child: Text(context.l10n.billingRetry),
            ),
          ],
        ),
      ),
    );
  }
}
