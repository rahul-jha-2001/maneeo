import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/core/models/quantity.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/billing/application/billing_workspace_state.dart';
import 'package:maneeo/features/billing/application/checkout_state.dart'
    show BillStockShortage;
import 'package:maneeo/features/billing/data/billing_catalog_reader.dart';
import 'package:maneeo/features/billing/data/billing_repository.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/bill_shortage.dart';
import 'package:maneeo/features/billing/domain/checkout.dart';
import 'package:maneeo/features/billing/domain/quantity_preview.dart';
import 'package:maneeo/features/billing/domain/sale_decision.dart';
import 'package:maneeo/features/inventory/application/quantity_entry.dart';
import 'package:maneeo/features/inventory/domain/barcode_resolution.dart';
import 'package:maneeo/features/inventory/domain/product.dart';
import 'package:maneeo/features/scanner/application/camera_failure.dart';
import 'package:uuid/uuid.dart';

/// Billing never restores or re-enables anything: it only refuses and points
/// the cashier to Inventory.
const _inactiveProductMessage =
    'This product is not currently active. Restore it from Inventory before selling.';
const _inactivePackMessage =
    'This pack is not currently sold. Turn it on in Inventory before selling.';
const _inactiveProductLineMessage =
    'This product is not currently active. Its quantity can still be changed, '
    'but not the way it is sold.';

class ScannerPauseLease {
  ScannerPauseLease._(this.id, this.reason, this._onRelease);

  final String id;
  final ScannerPauseReason reason;
  final void Function() _onRelease;
  bool _released = false;

  bool get isReleased => _released;

  void release() {
    if (_released) return;
    _released = true;
    _onRelease();
  }
}

/// Returns only open drafts visible to [currentUserId].
///
/// Drafts created by [currentUserId] and drafts with no recorded creator are
/// kept; drafts created by any other user are hidden.
List<Bill> filterDraftsForUser(List<Bill> drafts, String? currentUserId) {
  return drafts
      .where(
        (bill) =>
            bill.creatorUserId == null || bill.creatorUserId == currentUserId,
      )
      .toList();
}

class BillingWorkspaceController extends Notifier<BillingWorkspaceState> {
  BillingWorkspaceController({
    BillingRepository? billingRepository,
    BillingCatalogReader? catalogReader,
    Uuid? uuid,
  }) : _injectedBillingRepository = billingRepository,
       _injectedCatalogReader = catalogReader,
       _uuid = uuid ?? const Uuid();

  final BillingRepository? _injectedBillingRepository;
  final BillingCatalogReader? _injectedCatalogReader;
  final Uuid _uuid;
  final Map<String, String> _mutationKeys = {};
  final Map<ScannerPauseReason, Set<String>> _pauseLeaseIds = {};
  int _storeEpoch = 0;

  BillingRepository get _billingRepo =>
      _injectedBillingRepository ?? ref.read(billingRepositoryProvider);

  BillingCatalogReader get _catalogReader =>
      _injectedCatalogReader ?? ref.read(billingCatalogReaderProvider);

  String? _currentUserId() {
    final session = ref.read(sessionControllerProvider);
    return session is SessionReady ? session.user.id : null;
  }

  List<Bill> _visibleDrafts(List<Bill> drafts) =>
      filterDraftsForUser(drafts, _currentUserId());

  @override
  BillingWorkspaceState build() {
    final storeId = ref.watch(selectedStoreIdProvider);
    ref.watch(
      sessionControllerProvider.select(
        (session) => session is SessionReady ? session.user.id : null,
      ),
    );
    _storeEpoch++;
    _mutationKeys.clear();
    _pauseLeaseIds.clear();
    final draftSubscription = _billingRepo.watchDrafts().listen(
      _applyPersistedDrafts,
    );
    ref.onDispose(() => unawaited(draftSubscription.cancel()));
    return BillingWorkspaceState(isLoading: true, storeId: storeId);
  }

  void _applyPersistedDrafts(List<Bill> rawDrafts) {
    final storeId = ref.read(selectedStoreIdProvider);
    if (state.storeId != storeId) return;

    final drafts = _visibleDrafts(rawDrafts);
    final currentActiveId = state.activeBillId;
    final activeId = drafts.any((bill) => bill.id == currentActiveId)
        ? currentActiveId
        : drafts.firstOrNull?.id;
    final previousActive = state.activeBill;
    final nextActive = activeId == null
        ? null
        : drafts.where((bill) => bill.id == activeId).firstOrNull;
    final keepShortages =
        state.stockShortages.isNotEmpty &&
        previousActive != null &&
        nextActive != null &&
        previousActive.id == nextActive.id &&
        state.stockShortages.every((s) => s.billId == nextActive.id) &&
        _sameBillLineQuantities(previousActive.lines, nextActive.lines);
    state = state.copyWith(
      drafts: drafts,
      activeBillId: () => activeId,
      nextCursor: () => null,
      stockShortages: keepShortages ? () => state.stockShortages : null,
    );
  }

  static bool _sameBillLineQuantities(List<BillLine> a, List<BillLine> b) {
    if (a.length != b.length) return false;
    List<({String productId, int baseQuantity})> normalize(
      List<BillLine> lines,
    ) {
      final keys = [
        for (final line in lines)
          (productId: line.productId, baseQuantity: line.baseQuantity),
      ];
      keys.sort((x, y) {
        final byProduct = x.productId.compareTo(y.productId);
        return byProduct != 0
            ? byProduct
            : x.baseQuantity.compareTo(y.baseQuantity);
      });
      return keys;
    }

    final left = normalize(a);
    final right = normalize(b);
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }

  ({int epoch, String? storeId}) _captureStoreOperation() =>
      (epoch: _storeEpoch, storeId: ref.read(selectedStoreIdProvider));

  bool _isCurrentStoreOperation(({int epoch, String? storeId}) operation) {
    return operation.epoch == _storeEpoch &&
        operation.storeId == ref.read(selectedStoreIdProvider);
  }

  Future<void> loadInitial() async {
    final operation = _captureStoreOperation();
    final storeId = operation.storeId;
    state = state.copyWith(
      isLoading: true,
      errorMessage: () => null,
      storeId: () => storeId,
    );
    try {
      final page = await _billingRepo.listDrafts(limit: 50);

      // Guard: discard if the store changed while we were loading
      if (!_isCurrentStoreOperation(operation)) return;

      final drafts = _visibleDrafts(page.items);
      String? activeId = state.activeBillId;

      if (drafts.isEmpty) {
        activeId = null;
      } else {
        final stillExists = drafts.any((b) => b.id == activeId);
        if (!stillExists) {
          activeId = drafts.first.id;
        }
      }

      state = state.copyWith(
        drafts: drafts,
        activeBillId: () => activeId,
        nextCursor: () => page.nextCursor,
        isLoading: false,
        scannerStatus: ScannerStatus.ready,
        storeId: () => storeId,
      );
    } catch (e) {
      // Guard: discard if the store changed while we were loading
      if (!_isCurrentStoreOperation(operation)) return;

      state = state.copyWith(
        isLoading: false,
        errorMessage: () => e.toString(),
      );
    }
  }

  Future<void> loadMoreDrafts() async {
    if (state.isLoadingMore || state.nextCursor == null) return;
    final operation = _captureStoreOperation();
    final cursor = state.nextCursor;
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _billingRepo.listDrafts(limit: 50, cursor: cursor);
      if (!_isCurrentStoreOperation(operation)) return;
      final existingIds = state.drafts.map((b) => b.id).toSet();
      final newItems = _visibleDrafts(
        page.items,
      ).where((b) => !existingIds.contains(b.id));

      state = state.copyWith(
        drafts: [...state.drafts, ...newItems],
        nextCursor: () => page.nextCursor,
        isLoadingMore: false,
      );
    } catch (_) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(isLoadingMore: false);
    }
  }

  /// Reloads authoritative drafts. Returns whether the refresh completed for
  /// the current store, so lifecycle recovery can keep scanning paused on
  /// failure instead of starting the camera over stale state.
  Future<bool> refresh() async {
    final operation = _captureStoreOperation();
    state = state.copyWith(isRefreshing: true);
    try {
      final page = await _billingRepo.listDrafts(limit: 50);

      // Guard: discard if the store changed while we were refreshing
      if (!_isCurrentStoreOperation(operation)) return false;

      final drafts = _visibleDrafts(page.items);
      final currentActiveId = state.activeBillId;
      var activeId = currentActiveId;

      if (drafts.isEmpty) {
        activeId = null;
      } else if (!drafts.any((b) => b.id == activeId)) {
        activeId = drafts.first.id;
      }

      state = state.copyWith(
        drafts: drafts,
        activeBillId: () => activeId,
        nextCursor: () => page.nextCursor,
        isRefreshing: false,
      );
      return true;
    } catch (_) {
      // Guard: discard if the store changed while we were refreshing
      if (!_isCurrentStoreOperation(operation)) return false;

      state = state.copyWith(isRefreshing: false);
      return false;
    }
  }

  Future<void> activateBill(String billId) async {
    if (state.activeBillId == billId) return;

    final pauseLease = pauseScanner(ScannerPauseReason.billSwitching);
    state = state.copyWith(
      activeBillId: () => billId,
      generation: state.generation + 1,
      currentSession: () => null,
      scannerStatus: ScannerStatus.switchingBill,
      lastAddedLineId: () => null,
      lastAddedProductName: () => null,
      scanConfirmation: () => null,
    );
    pauseLease.release();
  }

  Future<Bill> createOrReuseEmptyDraft() async {
    final emptyDraft = state.drafts.where((b) => b.lines.isEmpty).firstOrNull;
    if (emptyDraft != null) {
      final alreadyActive = state.activeBillId == emptyDraft.id;
      await activateBill(emptyDraft.id);
      state = state.copyWith(
        generation: alreadyActive ? state.generation + 1 : state.generation,
        currentSession: () => null,
        scannerStatus: state.isScannerPaused
            ? state.scannerStatus
            : ScannerStatus.ready,
        lastAddedLineId: () => null,
        lastAddedProductName: () => null,
        scanConfirmation: () => null,
        errorMessage: () => null,
      );
      return emptyDraft;
    }

    final operation = _captureStoreOperation();
    state = state.copyWith(mutationInFlight: true);
    try {
      final newDraft = await _billingRepo.createDraft(
        idempotencyKey: _uuid.v4(),
      );
      if (!_isCurrentStoreOperation(operation)) return newDraft;
      // A local-first repository writes the draft to Drift before returning.
      // Its live query can therefore publish the same draft while this await is
      // suspended. Merge by identity so the command result and watch event can
      // never produce two widgets with the same bill key.
      final updatedDrafts = [
        newDraft,
        ...state.drafts.where((draft) => draft.id != newDraft.id),
      ];
      state = state.copyWith(
        drafts: updatedDrafts,
        activeBillId: () => newDraft.id,
        generation: state.generation + 1,
        mutationInFlight: false,
        scannerStatus: state.isScannerPaused
            ? state.scannerStatus
            : ScannerStatus.ready,
        currentSession: () => null,
        lastAddedLineId: () => null,
        lastAddedProductName: () => null,
        scanConfirmation: () => null,
      );
      return newDraft;
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) rethrow;
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () =>
            'Could not start bill: ${e is AppException ? e.message : e.toString()}',
      );
      rethrow;
    }
  }

  Future<ScanResolution> acceptDetection(String rawBarcode) async {
    if (state.isScannerPaused || state.scannerStatus != ScannerStatus.ready) {
      return const ScanResolutionDiscarded();
    }

    final activeBill = state.activeBill;
    if (activeBill == null) {
      return const ScanResolutionDiscarded();
    }

    final operation = _captureStoreOperation();
    final session = ScanSession(
      id: _uuid.v4(),
      billId: activeBill.id,
      billVersion: activeBill.version,
      barcode: rawBarcode,
      detectedAt: DateTime.now().toUtc(),
      generation: state.generation,
      storeId: operation.storeId,
    );

    state = state.copyWith(
      scannerStatus: ScannerStatus.lookingUp,
      currentSession: () => session,
      scanConfirmation: () => null,
    );

    final BarcodeResolution resolution;
    try {
      resolution = await _catalogReader.resolveBarcode(rawBarcode);
    } catch (e) {
      if (!_isCurrentStoreOperation(operation) ||
          session.generation != state.generation ||
          session.billId != state.activeBillId) {
        return const ScanResolutionDiscarded();
      }
      state = state.copyWith(
        scannerStatus: ScannerStatus.ready,
        currentSession: () => null,
        errorMessage: () => 'Lookup failed: $e',
      );
      return ScanResolutionRejected(e.toString());
    }

    if (!_isCurrentStoreOperation(operation) ||
        session.generation != state.generation ||
        session.billId != state.activeBillId) {
      return const ScanResolutionDiscarded();
    }

    switch (resolution) {
      case UnknownBarcodeResolution():
        state = state.copyWith(
          scannerStatus: ScannerStatus.notFound,
          currentSession: () => session,
        );
        return ScanResolutionNotFound(rawBarcode, session);

      case CatalogSuggestionResolution(:final suggestion):
        state = state.copyWith(
          scannerStatus: ScannerStatus.ready,
          currentSession: () => session,
        );
        return ScanResolutionSuggestion(suggestion, session);

      case InactiveProductResolution():
        state = state.copyWith(
          scannerStatus: ScannerStatus.ready,
          currentSession: () => null,
          errorMessage: () => _inactiveProductMessage,
        );
        return const ScanResolutionRejected(_inactiveProductMessage);

      case InactiveOptionResolution():
        state = state.copyWith(
          scannerStatus: ScannerStatus.ready,
          currentSession: () => null,
          errorMessage: () => _inactivePackMessage,
        );
        return const ScanResolutionRejected(_inactivePackMessage);

      case StoreAssignmentResolution(:final product, :final sellingOptionId):
        final decision = decideSale(product, scannedOptionId: sellingOptionId);

        switch (decision) {
          case DirectAdd(:final option, :final baseQuantity):
            state = state.copyWith(scannerStatus: ScannerStatus.adding);
            final payloadKey =
                '${session.billId}-${product.id}-${option.id}-$baseQuantity';
            final key = _mutationKeys[payloadKey] ?? _uuid.v4();
            _mutationKeys[payloadKey] = key;
            try {
              final updatedBill = await _billingRepo.addLine(
                AddBillLine(
                  billId: session.billId,
                  product: product,
                  sellingOption: option,
                  baseQuantity: baseQuantity,
                ),
                billVersion: session.billVersion,
                idempotencyKey: key,
              );
              if (!_isCurrentStoreOperation(operation)) {
                return const ScanResolutionDiscarded();
              }
              _updateDraftInList(updatedBill);
              _mutationKeys.remove(payloadKey);

              if (session.generation != state.generation ||
                  session.billId != state.activeBillId) {
                return const ScanResolutionDiscarded();
              }

              final preview = previewLine(
                option: option,
                baseQuantity: baseQuantity,
                stockBaseQuantity: product.stockBaseQuantity,
              );
              final totalStr = Money.fromPaise(preview.totalPaise).format();
              final cleanTotal = totalStr.endsWith('.00')
                  ? totalStr.substring(0, totalStr.length - 3)
                  : totalStr;
              final headline = '${option.label} added · $cleanTotal';
              final subline =
                  (product.baseUnit == BaseUnit.piece && baseQuantity == 1)
                  ? null
                  : 'Uses ${formatBaseQuantity(product.baseUnit, baseQuantity)} from stock';
              final confirmation = ScanConfirmation(
                headline: headline,
                subline: subline,
              );

              final productName = product.name;
              state = state.copyWith(
                scannerStatus: state.isScannerPaused
                    ? state.scannerStatus
                    : ScannerStatus.ready,
                currentSession: () => null,
                lastAddedLineId: () => updatedBill.lines.lastOrNull?.id,
                lastAddedProductName: () => productName,
                scanConfirmation: () => confirmation,
              );
              return ScanResolutionSuccess(
                product: product,
                option: option,
                baseQuantity: baseQuantity,
                bill: updatedBill,
              );
            } on VersionConflictException {
              if (!_isCurrentStoreOperation(operation) ||
                  session.generation != state.generation ||
                  session.billId != state.activeBillId) {
                return const ScanResolutionDiscarded();
              }
              _mutationKeys.remove(payloadKey);
              await refresh();
              state = state.copyWith(
                scannerStatus: ScannerStatus.ready,
                currentSession: () => null,
              );
              return const ScanResolutionDiscarded();
            } on NetworkUnavailableException catch (e) {
              if (!_isCurrentStoreOperation(operation) ||
                  session.generation != state.generation ||
                  session.billId != state.activeBillId) {
                return const ScanResolutionDiscarded();
              }
              state = state.copyWith(
                scannerStatus: ScannerStatus.ready,
                currentSession: () => null,
                errorMessage: () => e.message,
              );
              return ScanResolutionRejected(e.message);
            } on ProductInactiveException {
              if (!_isCurrentStoreOperation(operation) ||
                  session.generation != state.generation ||
                  session.billId != state.activeBillId) {
                return const ScanResolutionDiscarded();
              }
              _mutationKeys.remove(payloadKey);
              state = state.copyWith(
                scannerStatus: ScannerStatus.ready,
                currentSession: () => null,
                errorMessage: () => _inactiveProductMessage,
              );
              return const ScanResolutionRejected(_inactiveProductMessage);
            } on SellingOptionInactiveException {
              if (!_isCurrentStoreOperation(operation) ||
                  session.generation != state.generation ||
                  session.billId != state.activeBillId) {
                return const ScanResolutionDiscarded();
              }
              _mutationKeys.remove(payloadKey);
              state = state.copyWith(
                scannerStatus: ScannerStatus.ready,
                currentSession: () => null,
                errorMessage: () => _inactivePackMessage,
              );
              return const ScanResolutionRejected(_inactivePackMessage);
            } catch (e) {
              if (!_isCurrentStoreOperation(operation) ||
                  session.generation != state.generation ||
                  session.billId != state.activeBillId) {
                return const ScanResolutionDiscarded();
              }
              _mutationKeys.remove(payloadKey);
              state = state.copyWith(
                scannerStatus: ScannerStatus.ready,
                currentSession: () => null,
                errorMessage: () => e.toString(),
              );
              return ScanResolutionRejected(e.toString());
            }

          case NeedsSheet(:final preselected):
            state = state.copyWith(
              scannerStatus: ScannerStatus.needsQuantity,
              currentSession: () => session,
            );
            return ScanResolutionNeedsQuantity(product, preselected, session);

          case NoActiveOption():
            state = state.copyWith(
              scannerStatus: ScannerStatus.ready,
              currentSession: () => null,
              errorMessage: () => 'This product has no active selling option',
            );
            return const ScanResolutionRejected(
              'This product has no active selling option',
            );

          case InvalidScannedOption():
            state = state.copyWith(
              scannerStatus: ScannerStatus.ready,
              currentSession: () => null,
              errorMessage: () => 'That pack barcode is no longer valid. Review the product before selling.',
            );
            return const ScanResolutionRejected(
              'That pack barcode is no longer valid. Review the product before selling.',
            );
        }
    }
  }

  Future<void> addResolvedProduct({
    required ScanSession session,
    required Product product,
    required SellingOption sellingOption,
    required int baseQuantity,
  }) async {
    if (session.storeId != null && session.storeId != state.storeId) return;
    final operation = _captureStoreOperation();
    final payloadKey =
        'add-${session.billId}-${product.id}-${sellingOption.id}-$baseQuantity';
    final key = _mutationKeys[payloadKey] ?? _uuid.v4();
    _mutationKeys[payloadKey] = key;

    state = state.copyWith(mutationInFlight: true);
    try {
      final updatedBill = await _billingRepo.addLine(
        AddBillLine(
          billId: session.billId,
          product: product,
          sellingOption: sellingOption,
          baseQuantity: baseQuantity,
        ),
        billVersion: session.billVersion,
        idempotencyKey: key,
      );
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);

      _updateDraftInList(updatedBill);
      final preview = previewLine(
        option: sellingOption,
        baseQuantity: baseQuantity,
        stockBaseQuantity: product.stockBaseQuantity,
      );
      final totalStr = Money.fromPaise(preview.totalPaise).format();
      final cleanTotal = totalStr.endsWith('.00')
          ? totalStr.substring(0, totalStr.length - 3)
          : totalStr;
      final headline = '${sellingOption.label} added · $cleanTotal';
      final subline = (product.baseUnit == BaseUnit.piece && baseQuantity == 1)
          ? null
          : 'Uses ${formatBaseQuantity(product.baseUnit, baseQuantity)} from stock';
      final confirmation = ScanConfirmation(
        headline: headline,
        subline: subline,
      );

      state = state.copyWith(
        mutationInFlight: false,
        scannerStatus: state.isScannerPaused
            ? state.scannerStatus
            : ScannerStatus.ready,
        currentSession: () => null,
        lastAddedLineId: () => updatedBill.lines.lastOrNull?.id,
        lastAddedProductName: () => product.name,
        scanConfirmation: () => confirmation,
      );
    } on VersionConflictException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(
        mutationInFlight: false,
        scannerStatus: ScannerStatus.ready,
        currentSession: () => null,
      );
    } on ProductInactiveException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      state = state.copyWith(
        mutationInFlight: false,
        scannerStatus: ScannerStatus.ready,
        currentSession: () => null,
        errorMessage: () => _inactiveProductMessage,
      );
    } on SellingOptionInactiveException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      state = state.copyWith(
        mutationInFlight: false,
        scannerStatus: ScannerStatus.ready,
        currentSession: () => null,
        errorMessage: () => _inactivePackMessage,
      );
    } on NetworkUnavailableException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.message,
      );
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.toString(),
      );
      rethrow;
    }
  }

  /// Updates one line's quantity, optionally replacing its selling option in
  /// the same single PATCH. A retry of the same intended payload reuses the
  /// idempotency key; a changed payload gets a new one.
  Future<void> updateActiveBillLineQuantity(
    String lineId,
    int baseQuantity, {
    String? sellingOptionId,
  }) async {
    final active = state.activeBill;
    if (active == null) return;
    final operation = _captureStoreOperation();

    final payloadKey = 'set-$lineId-$baseQuantity-${sellingOptionId ?? ''}';
    final key = _mutationKeys[payloadKey] ?? _uuid.v4();
    _mutationKeys[payloadKey] = key;

    state = state.copyWith(mutationInFlight: true);
    try {
      final updated = await _billingRepo.updateLineQuantity(
        billId: active.id,
        billVersion: active.version,
        lineId: lineId,
        baseQuantity: baseQuantity,
        sellingOptionId: sellingOptionId,
        idempotencyKey: key,
      );
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      _updateDraftInList(updated);
      state = state.copyWith(mutationInFlight: false);
    } on ProductInactiveException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => _inactiveProductLineMessage,
      );
    } on SellingOptionInactiveException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => 'That selling option is no longer available. The line is unchanged.',
      );
    } on VersionConflictException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => 'Bill was modified elsewhere. Reloaded latest.',
      );
    } on NetworkUnavailableException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.message,
      );
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.toString(),
      );
      rethrow;
    }
  }

  Future<void> removeActiveBillLine(String lineId) async {
    final active = state.activeBill;
    if (active == null) return;
    final operation = _captureStoreOperation();

    final payloadKey = 'del-$lineId';
    final key = _mutationKeys[payloadKey] ?? _uuid.v4();
    _mutationKeys[payloadKey] = key;

    state = state.copyWith(mutationInFlight: true);
    try {
      final updated = await _billingRepo.removeLine(
        billId: active.id,
        billVersion: active.version,
        lineId: lineId,
        idempotencyKey: key,
      );
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      _updateDraftInList(updated);
      state = state.copyWith(mutationInFlight: false);
    } on VersionConflictException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(mutationInFlight: false);
    } on NetworkUnavailableException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.message,
      );
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.toString(),
      );
      rethrow;
    }
  }

  Future<void> renameActiveBill(String? name) async {
    final active = state.activeBill;
    if (active == null) return;
    final operation = _captureStoreOperation();

    state = state.copyWith(mutationInFlight: true);
    try {
      final updated = await _billingRepo.renameDraft(
        billId: active.id,
        billVersion: active.version,
        displayName: name,
        idempotencyKey: _uuid.v4(),
      );
      if (!_isCurrentStoreOperation(operation)) return;
      _updateDraftInList(updated);
      state = state.copyWith(mutationInFlight: false);
    } on VersionConflictException {
      if (!_isCurrentStoreOperation(operation)) return;
      await refresh();
      state = state.copyWith(mutationInFlight: false);
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.toString(),
      );
      rethrow;
    }
  }

  Future<void> cancelActiveBill() async {
    final active = state.activeBill;
    if (active == null) return;
    final operation = _captureStoreOperation();

    state = state.copyWith(mutationInFlight: true);
    try {
      await _billingRepo.cancelDraft(
        billId: active.id,
        billVersion: active.version,
        idempotencyKey: _uuid.v4(),
      );
      if (!_isCurrentStoreOperation(operation)) return;

      final remaining = state.drafts.where((b) => b.id != active.id).toList();
      String? nextActiveId;
      if (remaining.isNotEmpty) {
        nextActiveId = remaining.first.id;
      }

      state = state.copyWith(
        drafts: remaining,
        activeBillId: () => nextActiveId,
        generation: state.generation + 1,
        mutationInFlight: false,
      );

      if (remaining.isEmpty) {
        await createOrReuseEmptyDraft();
      }
    } on VersionConflictException {
      if (!_isCurrentStoreOperation(operation)) return;
      await refresh();
      state = state.copyWith(mutationInFlight: false);
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.toString(),
      );
      rethrow;
    }
  }

  Future<Bill> checkoutActiveBill(CheckoutRequest request) async {
    final active = state.activeBill;
    if (active == null) {
      throw const ValidationException('No active bill to checkout');
    }
    final operation = _captureStoreOperation();

    state = state.copyWith(mutationInFlight: true);
    try {
      final completed = await _billingRepo.checkout(
        billId: active.id,
        billVersion: active.version,
        request: request,
        idempotencyKey: _uuid.v4(),
      );
      if (!_isCurrentStoreOperation(operation)) return completed;

      final remaining = state.drafts.where((b) => b.id != active.id).toList();
      String? nextActiveId = remaining.firstOrNull?.id;

      state = state.copyWith(
        drafts: remaining,
        activeBillId: () => nextActiveId,
        generation: state.generation + 1,
        mutationInFlight: false,
      );

      if (remaining.isEmpty) {
        unawaited(createOrReuseEmptyDraft());
      }

      return completed;
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) rethrow;
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.toString(),
      );
      rethrow;
    }
  }

  Future<void> handleBillCheckedOut(String billId) async {
    if (!state.drafts.any((bill) => bill.id == billId)) return;
    final remaining = state.drafts.where((b) => b.id != billId).toList();
    String? nextActiveId = remaining.firstOrNull?.id;
    state = state.copyWith(
      drafts: remaining,
      activeBillId: () => nextActiveId,
      generation: state.generation + 1,
    );
    if (remaining.isEmpty) {
      await createOrReuseEmptyDraft();
    }
  }

  /// Marks a checkout shortage on the active bill. A result for any other
  /// bill (switched away, completed, refreshed out of the list) is dropped so
  /// the marker never lands on a different draft.
  void applyStockShortage(BillStockShortage result) {
    applyStockShortages(result.billId, [result.shortage]);
  }

  /// Marks every short product on the active bill. Shortages for any other
  /// bill are dropped so markers never land on a different draft.
  void applyStockShortages(String billId, List<StockShortage> shortages) {
    final active = state.activeBill;
    if (active == null || active.id != billId || shortages.isEmpty) return;
    state = state.copyWith(
      stockShortages: () => [
        for (final shortage in shortages)
          BillStockShortage(billId: billId, shortage: shortage),
      ],
    );
  }

  /// Computes stock shortages for [bill] (defaulting to the active bill) using
  /// only the local Drift catalogue cache, with no network call.
  Future<List<BillLineShortage>> localShortagesForBill([Bill? bill]) async {
    final target = bill ?? state.activeBill;
    if (target == null || target.lines.isEmpty) return const [];
    final productIds = {for (final line in target.lines) line.productId};
    final stockByProductId = <String, int>{};
    for (final id in productIds) {
      final product = await _catalogReader.getById(id);
      if (product != null) {
        stockByProductId[id] = product.stockBaseQuantity;
      }
    }
    return findBillShortages(target.lines, stockByProductId);
  }

  ScannerStatus _resolveScannerStatus({
    Set<ScannerPauseReason>? pauseReasons,
    bool? isCameraAvailable,
    Bill? activeBill,
    bool overrideActiveBill = false,
  }) {
    final cameraOk = isCameraAvailable ?? state.isCameraAvailable;
    if (!cameraOk) {
      return ScannerStatus.cameraUnavailable;
    }
    final reasons = pauseReasons ?? state.scannerPauseReasons;
    final bill = overrideActiveBill
        ? activeBill
        : (activeBill ?? state.activeBill);
    final isReady = reasons.isEmpty && bill != null;
    if (isReady) {
      return ScannerStatus.ready;
    }
    return ScannerStatus.paused;
  }

  Set<ScannerPauseReason> get _activePauseReasons => _pauseLeaseIds.entries
      .where((entry) => entry.value.isNotEmpty)
      .map((entry) => entry.key)
      .toSet();

  ScannerPauseLease pauseScanner(ScannerPauseReason reason) {
    debugPrint('PAUSE SCANNER: $reason');
    final leaseId = _uuid.v4();
    _pauseLeaseIds.putIfAbsent(reason, () => <String>{}).add(leaseId);
    final updatedReasons = _activePauseReasons;
    state = state.copyWith(
      scannerPauseReasons: updatedReasons,
      generation: state.generation + 1,
      currentSession: () => null,
      scannerStatus: _resolveScannerStatus(pauseReasons: updatedReasons),
    );
    return ScannerPauseLease._(
      leaseId,
      reason,
      () => _releasePauseLease(reason, leaseId),
    );
  }

  /// Compatibility release for callers that do not retain their lease.
  /// New scoped work should release the [ScannerPauseLease] it acquired.
  void resumeScanner(ScannerPauseReason reason) {
    debugPrint(
      'RESUME SCANNER: $reason (leases=${_pauseLeaseIds[reason]?.length})',
    );
    final leaseId = _pauseLeaseIds[reason]?.firstOrNull;
    if (leaseId == null) return;
    _releasePauseLease(reason, leaseId);
  }

  void _releasePauseLease(ScannerPauseReason reason, String leaseId) {
    final leases = _pauseLeaseIds[reason];
    if (leases == null || !leases.remove(leaseId)) return;
    if (leases.isEmpty) _pauseLeaseIds.remove(reason);
    final updatedReasons = _activePauseReasons;
    state = state.copyWith(
      scannerPauseReasons: updatedReasons,
      scannerStatus: _resolveScannerStatus(pauseReasons: updatedReasons),
    );
  }

  void clearPauseReason(ScannerPauseReason reason) {
    if (!_pauseLeaseIds.containsKey(reason)) return;
    _pauseLeaseIds.remove(reason);
    final updatedReasons = _activePauseReasons;
    state = state.copyWith(
      scannerPauseReasons: updatedReasons,
      scannerStatus: _resolveScannerStatus(pauseReasons: updatedReasons),
    );
  }

  void beginBillReview() {
    if (state.drawerState == BillingDrawerState.expanded) return;
    _pauseLeaseIds[ScannerPauseReason.billExpanded] = {'bill-expanded'};
    final updatedReasons = _activePauseReasons;
    state = state.copyWith(
      drawerState: BillingDrawerState.expanded,
      scannerPauseReasons: updatedReasons,
      generation: state.generation + 1,
      currentSession: () => null,
      scannerStatus: _resolveScannerStatus(pauseReasons: updatedReasons),
    );
  }

  void finishBillReviewCollapse() {
    if (state.drawerState == BillingDrawerState.collapsed) return;
    _pauseLeaseIds.remove(ScannerPauseReason.billExpanded);
    final updatedReasons = _activePauseReasons;
    state = state.copyWith(
      drawerState: BillingDrawerState.collapsed,
      scannerPauseReasons: updatedReasons,
      scannerStatus: _resolveScannerStatus(pauseReasons: updatedReasons),
    );
  }

  void setCameraAvailable(bool available) {
    if (available) {
      clearCameraFailure();
      return;
    }
    reportCameraFailure(const CameraFailure(CameraFailureKind.unavailable));
  }

  /// Presents a typed camera failure and keeps scanning paused until recovery.
  void reportCameraFailure(CameraFailure failure) {
    _pauseLeaseIds[ScannerPauseReason.cameraUnavailable] = {
      'camera-unavailable',
    };
    final updatedReasons = _activePauseReasons;
    state = state.copyWith(
      cameraFailure: () => failure,
      scannerPauseReasons: updatedReasons,
      generation: state.generation + 1,
      currentSession: () => null,
      scannerStatus: ScannerStatus.cameraUnavailable,
    );
  }

  /// Clears only the camera failure and its pause lease. Unrelated pauses stay
  /// in force and determine the resulting scanner status.
  void clearCameraFailure() {
    final hadCameraPause = _pauseLeaseIds.containsKey(
      ScannerPauseReason.cameraUnavailable,
    );
    if (state.cameraFailure == null && !hadCameraPause) return;

    _pauseLeaseIds.remove(ScannerPauseReason.cameraUnavailable);
    final updatedReasons = _activePauseReasons;
    state = state.copyWith(
      cameraFailure: () => null,
      scannerPauseReasons: updatedReasons,
      scannerStatus: _resolveScannerStatus(
        isCameraAvailable: true,
        pauseReasons: updatedReasons,
      ),
    );
  }

  void resetScanner() {
    _pauseLeaseIds.remove(ScannerPauseReason.error);
    _pauseLeaseIds.remove(ScannerPauseReason.cameraUnavailable);
    final updatedReasons = _activePauseReasons;
    state = state.copyWith(
      generation: state.generation + 1,
      currentSession: () => null,
      cameraFailure: () => null,
      scannerPauseReasons: updatedReasons,
      scannerStatus: _resolveScannerStatus(
        isCameraAvailable: true,
        pauseReasons: updatedReasons,
      ),
    );
  }

  void clearHighlight() {
    state = state.copyWith(
      lastAddedLineId: () => null,
      lastAddedProductName: () => null,
    );
  }

  void clearError() {
    state = state.copyWith(errorMessage: () => null);
  }

  void _updateDraftInList(Bill updatedBill) {
    final newDrafts = state.drafts.map((bill) {
      return bill.id == updatedBill.id ? updatedBill : bill;
    }).toList();
    state = state.copyWith(drafts: newDrafts);
  }
}

final billingWorkspaceControllerProvider =
    NotifierProvider<BillingWorkspaceController, BillingWorkspaceState>(
      BillingWorkspaceController.new,
    );
