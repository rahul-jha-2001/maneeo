import 'package:maneeo/features/billing/application/checkout_state.dart'
    show BillStockShortage;
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/scanner/application/camera_failure.dart';

enum ScannerStatus {
  ready,
  lookingUp,
  adding,
  added,
  needsQuantity,
  notFound,
  rejected,
  switchingBill,
  cameraUnavailable,
  paused,
}

enum BillingDrawerState { collapsed, expanded }

enum ScannerPauseReason {
  billExpanded,
  sheetOpen,
  suggestionCapture,
  checkoutOpen,
  backgrounded,
  billSwitching,
  error,
  cameraUnavailable,
}

final class ScanSession {
  const ScanSession({
    required this.id,
    required this.billId,
    required this.billVersion,
    required this.barcode,
    required this.detectedAt,
    required this.generation,
    this.storeId,
  });

  final String id;
  final String billId;
  final int billVersion;
  final String barcode;
  final DateTime detectedAt;
  final int generation;
  final String? storeId;
}

sealed class ScanResolution {
  const ScanResolution();
}

final class ScanResolutionSuggestion extends ScanResolution {
  const ScanResolutionSuggestion(this.suggestion, this.session);
  final CatalogSuggestion suggestion;
  final ScanSession session;
}

final class ScanResolutionNeedsQuantity extends ScanResolution {
  const ScanResolutionNeedsQuantity(
    this.product,
    this.preselected,
    this.session,
  );
  final Product product;
  final SellingOption preselected;
  final ScanSession session;
}

final class ScanResolutionSuccess extends ScanResolution {
  const ScanResolutionSuccess({
    required this.product,
    required this.option,
    required this.baseQuantity,
    required this.bill,
  });
  final Product product;
  final SellingOption option;
  final int baseQuantity;
  final Bill bill;
}

final class ScanResolutionNotFound extends ScanResolution {
  const ScanResolutionNotFound(this.barcode, this.session);
  final String barcode;
  final ScanSession session;
}

final class ScanResolutionRejected extends ScanResolution {
  const ScanResolutionRejected(this.reason);
  final String reason;
}

final class ScanResolutionDiscarded extends ScanResolution {
  const ScanResolutionDiscarded();
}

final class ScanConfirmation {
  const ScanConfirmation({required this.headline, this.subline});

  final String headline;
  final String? subline;
}

final class BillingWorkspaceState {
  const BillingWorkspaceState({
    this.drafts = const [],
    this.nextCursor,
    this.activeBillId,
    this.storeId,
    this.isLoading = false,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.mutationInFlight = false,
    this.scannerStatus = ScannerStatus.ready,
    this.currentSession,
    this.generation = 0,
    this.lastAddedLineId,
    this.lastAddedProductName,
    this.scanConfirmation,
    this.cameraFailure,
    this.drawerState = BillingDrawerState.collapsed,
    this.errorMessage,
    this.scannerPauseReasons = const {},
    this.stockShortages = const [],
  });

  final List<Bill> drafts;
  final String? nextCursor;
  final String? activeBillId;
  final String? storeId;
  final bool isLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool mutationInFlight;
  final ScannerStatus scannerStatus;
  final ScanSession? currentSession;
  final int generation;
  final String? lastAddedLineId;
  final String? lastAddedProductName;
  final ScanConfirmation? scanConfirmation;
  final CameraFailure? cameraFailure;

  /// Compatibility accessor during the migration to typed camera failures.
  bool get isCameraAvailable => cameraFailure == null;

  final BillingDrawerState drawerState;
  final String? errorMessage;
  final Set<ScannerPauseReason> scannerPauseReasons;

  /// Checkout or pre-pay shortages for the active bill. They describe the bill
  /// as it was when checked, so they are dropped whenever drafts or the active
  /// bill change.
  final List<BillStockShortage> stockShortages;

  /// First shortage for callers expecting a single [BillStockShortage].
  BillStockShortage? get stockShortage => stockShortages.firstOrNull;

  Bill? get activeBill {
    if (activeBillId == null) return drafts.firstOrNull;
    for (final bill in drafts) {
      if (bill.id == activeBillId) return bill;
    }
    return drafts.firstOrNull;
  }

  bool get isScannerPaused =>
      scannerPauseReasons.isNotEmpty ||
      scannerStatus == ScannerStatus.paused ||
      !isCameraAvailable;

  BillingWorkspaceState copyWith({
    List<Bill>? drafts,
    String? Function()? nextCursor,
    String? Function()? activeBillId,
    String? Function()? storeId,
    bool? isLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? mutationInFlight,
    ScannerStatus? scannerStatus,
    ScanSession? Function()? currentSession,
    int? generation,
    String? Function()? lastAddedLineId,
    String? Function()? lastAddedProductName,
    ScanConfirmation? Function()? scanConfirmation,
    CameraFailure? Function()? cameraFailure,
    BillingDrawerState? drawerState,
    String? Function()? errorMessage,
    Set<ScannerPauseReason>? scannerPauseReasons,
    List<BillStockShortage> Function()? stockShortages,
  }) {
    return BillingWorkspaceState(
      drafts: drafts ?? this.drafts,
      nextCursor: nextCursor != null ? nextCursor() : this.nextCursor,
      activeBillId: activeBillId != null ? activeBillId() : this.activeBillId,
      storeId: storeId != null ? storeId() : this.storeId,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      mutationInFlight: mutationInFlight ?? this.mutationInFlight,
      scannerStatus: scannerStatus ?? this.scannerStatus,
      currentSession: currentSession != null
          ? currentSession()
          : this.currentSession,
      generation: generation ?? this.generation,
      lastAddedLineId: lastAddedLineId != null
          ? lastAddedLineId()
          : this.lastAddedLineId,
      lastAddedProductName: lastAddedProductName != null
          ? lastAddedProductName()
          : this.lastAddedProductName,
      scanConfirmation: scanConfirmation != null
          ? scanConfirmation()
          : this.scanConfirmation,
      cameraFailure: cameraFailure != null
          ? cameraFailure()
          : this.cameraFailure,
      drawerState: drawerState ?? this.drawerState,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      scannerPauseReasons: scannerPauseReasons ?? this.scannerPauseReasons,
      stockShortages: stockShortages != null
          ? stockShortages()
          : (drafts != null || activeBillId != null)
          ? const []
          : this.stockShortages,
    );
  }
}
