import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/application/billing_workspace_state.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/inventory/data/product_repository.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:uuid/uuid.dart';

bool requiresQuantity(Product product) {
  if (product.baseUnit != BaseUnit.piece) return true;
  if (product.sellingOptions.length != 1) return true;
  final option = product.sellingOptions.single;
  return option.baseUnitsPerInputUnit != 1 || option.pricedBaseQuantity != 1;
}

class BillingWorkspaceController extends Notifier<BillingWorkspaceState> {
  BillingWorkspaceController({
    BillingRepository? billingRepository,
    ProductRepository? productRepository,
    Uuid? uuid,
  }) : _injectedBillingRepository = billingRepository,
       _injectedProductRepository = productRepository,
       _uuid = uuid ?? const Uuid();

  final BillingRepository? _injectedBillingRepository;
  final ProductRepository? _injectedProductRepository;
  final Uuid _uuid;
  final Map<String, String> _mutationKeys = {};

  BillingRepository get _billingRepo =>
      _injectedBillingRepository ?? ref.read(billingRepositoryProvider);

  ProductRepository get _productRepo =>
      _injectedProductRepository ?? ref.read(productRepositoryProvider);

  @override
  BillingWorkspaceState build() {
    return const BillingWorkspaceState(isLoading: true);
  }

  Future<void> loadInitial() async {
    state = state.copyWith(isLoading: true, errorMessage: () => null);
    try {
      final page = await _billingRepo.listDrafts(limit: 50);
      List<Bill> drafts = List.of(page.items);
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
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: () => e.toString(),
      );
    }
  }

  Future<void> loadMoreDrafts() async {
    if (state.isLoadingMore || state.nextCursor == null) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _billingRepo.listDrafts(
        limit: 50,
        cursor: state.nextCursor,
      );
      final existingIds = state.drafts.map((b) => b.id).toSet();
      final newItems = page.items.where((b) => !existingIds.contains(b.id));

      state = state.copyWith(
        drafts: [...state.drafts, ...newItems],
        nextCursor: () => page.nextCursor,
        isLoadingMore: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingMore: false);
    }
  }

  Future<void> refresh() async {
    state = state.copyWith(isRefreshing: true);
    try {
      final page = await _billingRepo.listDrafts(limit: 50);
      final currentActiveId = state.activeBillId;
      var activeId = currentActiveId;

      if (page.items.isNotEmpty && !page.items.any((b) => b.id == activeId)) {
        activeId = page.items.first.id;
      }

      state = state.copyWith(
        drafts: page.items,
        activeBillId: () => activeId,
        nextCursor: () => page.nextCursor,
        isRefreshing: false,
      );
    } catch (_) {
      state = state.copyWith(isRefreshing: false);
    }
  }

  Future<void> activateBill(String billId) async {
    if (state.activeBillId == billId) return;

    state = state.copyWith(
      activeBillId: () => billId,
      generation: state.generation + 1,
      currentSession: () => null,
      scannerStatus: state.isScannerPaused
          ? state.scannerStatus
          : ScannerStatus.ready,
      lastAddedLineId: () => null,
      lastAddedProductName: () => null,
    );
  }

  Future<Bill> createOrReuseEmptyDraft() async {
    final emptyDraft = state.drafts.where((b) => b.lines.isEmpty).firstOrNull;
    if (emptyDraft != null) {
      await activateBill(emptyDraft.id);
      return emptyDraft;
    }

    state = state.copyWith(mutationInFlight: true);
    try {
      final newDraft = await _billingRepo.createDraft(
        idempotencyKey: _uuid.v4(),
      );
      final updatedDrafts = [newDraft, ...state.drafts];
      state = state.copyWith(
        drafts: updatedDrafts,
        activeBillId: () => newDraft.id,
        generation: state.generation + 1,
        mutationInFlight: false,
        scannerStatus: state.isScannerPaused
            ? state.scannerStatus
            : ScannerStatus.ready,
        currentSession: () => null,
      );
      return newDraft;
    } catch (e) {
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () =>
            'Could not start bill: ${e is AppException ? e.message : e.toString()}',
      );
      rethrow;
    } finally {
      state = state.copyWith(mutationInFlight: false);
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

    final session = ScanSession(
      id: _uuid.v4(),
      billId: activeBill.id,
      billVersion: activeBill.version,
      barcode: rawBarcode,
      detectedAt: DateTime.now().toUtc(),
      generation: state.generation,
    );

    state = state.copyWith(
      scannerStatus: ScannerStatus.lookingUp,
      currentSession: () => session,
    );

    final Product? product;
    try {
      product = await _productRepo.findByBarcode(rawBarcode);
    } catch (e) {
      if (session.generation != state.generation ||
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

    if (session.generation != state.generation ||
        session.billId != state.activeBillId) {
      return const ScanResolutionDiscarded();
    }

    if (product == null) {
      state = state.copyWith(
        scannerStatus: ScannerStatus.notFound,
        currentSession: () => session,
      );
      return ScanResolutionNotFound(rawBarcode, session);
    }

    if (requiresQuantity(product)) {
      state = state.copyWith(
        scannerStatus: ScannerStatus.needsQuantity,
        currentSession: () => session,
      );
      return ScanResolutionNeedsQuantity(product, session);
    }

    state = state.copyWith(scannerStatus: ScannerStatus.adding);
    final payloadKey = '${session.billId}-${product.id}-whole-1';
    final key = _mutationKeys[payloadKey] ?? _uuid.v4();
    _mutationKeys[payloadKey] = key;
    try {
      final updatedBill = await _billingRepo.addLine(
        AddBillLine(
          billId: session.billId,
          product: product,
          sellingOption: product.sellingOptions.single,
          baseQuantity: 1,
        ),
        billVersion: session.billVersion,
        idempotencyKey: key,
      );
      _mutationKeys.remove(payloadKey);

      _updateDraftInList(updatedBill);

      final productName = product.name;
      state = state.copyWith(
        scannerStatus: state.isScannerPaused
            ? state.scannerStatus
            : ScannerStatus.ready,
        currentSession: () => null,
        lastAddedLineId: () => updatedBill.lines.lastOrNull?.id,
        lastAddedProductName: () => productName,
      );
      return ScanResolutionSuccess(product, updatedBill);
    } on VersionConflictException {
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(
        scannerStatus: ScannerStatus.ready,
        currentSession: () => null,
      );
      return const ScanResolutionDiscarded();
    } on NetworkUnavailableException catch (e) {
      state = state.copyWith(
        scannerStatus: ScannerStatus.ready,
        currentSession: () => null,
        errorMessage: () => e.message,
      );
      return ScanResolutionRejected(e.message);
    } catch (e) {
      _mutationKeys.remove(payloadKey);
      state = state.copyWith(
        scannerStatus: ScannerStatus.ready,
        currentSession: () => null,
        errorMessage: () => e.toString(),
      );
      return ScanResolutionRejected(e.toString());
    }
  }

  Future<void> addResolvedProduct({
    required ScanSession session,
    required Product product,
    required SellingOption sellingOption,
    required int baseQuantity,
  }) async {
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
      _mutationKeys.remove(payloadKey);

      _updateDraftInList(updatedBill);
      state = state.copyWith(
        mutationInFlight: false,
        scannerStatus: state.isScannerPaused
            ? state.scannerStatus
            : ScannerStatus.ready,
        currentSession: () => null,
        lastAddedLineId: () => updatedBill.lines.lastOrNull?.id,
        lastAddedProductName: () => product.name,
      );
    } on VersionConflictException {
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(
        mutationInFlight: false,
        scannerStatus: ScannerStatus.ready,
        currentSession: () => null,
      );
    } on NetworkUnavailableException catch (e) {
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.message,
      );
    } catch (e) {
      _mutationKeys.remove(payloadKey);
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.toString(),
      );
      rethrow;
    }
  }

  Future<void> updateActiveBillLineQuantity(
    String lineId,
    int baseQuantity,
  ) async {
    final active = state.activeBill;
    if (active == null) return;

    final payloadKey = 'set-$lineId-$baseQuantity';
    final key = _mutationKeys[payloadKey] ?? _uuid.v4();
    _mutationKeys[payloadKey] = key;

    state = state.copyWith(mutationInFlight: true);
    try {
      final updated = await _billingRepo.updateLineQuantity(
        billId: active.id,
        billVersion: active.version,
        lineId: lineId,
        baseQuantity: baseQuantity,
        idempotencyKey: key,
      );
      _mutationKeys.remove(payloadKey);
      _updateDraftInList(updated);
      state = state.copyWith(mutationInFlight: false);
    } on VersionConflictException {
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => 'Bill was modified elsewhere. Reloaded latest.',
      );
    } on NetworkUnavailableException catch (e) {
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.message,
      );
    } catch (e) {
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
      _mutationKeys.remove(payloadKey);
      _updateDraftInList(updated);
      state = state.copyWith(mutationInFlight: false);
    } on VersionConflictException {
      _mutationKeys.remove(payloadKey);
      await refresh();
      state = state.copyWith(mutationInFlight: false);
    } on NetworkUnavailableException catch (e) {
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.message,
      );
    } catch (e) {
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

    state = state.copyWith(mutationInFlight: true);
    try {
      final updated = await _billingRepo.renameDraft(
        billId: active.id,
        billVersion: active.version,
        displayName: name,
        idempotencyKey: _uuid.v4(),
      );
      _updateDraftInList(updated);
      state = state.copyWith(mutationInFlight: false);
    } on VersionConflictException {
      await refresh();
      state = state.copyWith(mutationInFlight: false);
    } catch (e) {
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

    state = state.copyWith(mutationInFlight: true);
    try {
      await _billingRepo.cancelDraft(
        billId: active.id,
        billVersion: active.version,
        idempotencyKey: _uuid.v4(),
      );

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
      await refresh();
      state = state.copyWith(mutationInFlight: false);
    } catch (e) {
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

    state = state.copyWith(mutationInFlight: true);
    try {
      final completed = await _billingRepo.checkout(
        billId: active.id,
        billVersion: active.version,
        request: request,
        idempotencyKey: _uuid.v4(),
      );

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
      state = state.copyWith(
        mutationInFlight: false,
        errorMessage: () => e.toString(),
      );
      rethrow;
    }
  }

  void handleBillCheckedOut(String billId) {
    final remaining = state.drafts.where((b) => b.id != billId).toList();
    String? nextActiveId = remaining.firstOrNull?.id;
    state = state.copyWith(
      drafts: remaining,
      activeBillId: () => nextActiveId,
      generation: state.generation + 1,
    );
    if (remaining.isEmpty) {
      unawaited(createOrReuseEmptyDraft());
    }
  }

  void pauseScanner(ScannerPauseReason reason) {
    final updatedReasons = Set<ScannerPauseReason>.from(
      state.scannerPauseReasons,
    )..add(reason);
    state = state.copyWith(
      scannerPauseReasons: updatedReasons,
      generation: state.generation + 1,
      currentSession: () => null,
      scannerStatus: ScannerStatus.paused,
    );
  }

  void resumeScanner(ScannerPauseReason reason) {
    final updatedReasons = Set<ScannerPauseReason>.from(
      state.scannerPauseReasons,
    )..remove(reason);
    state = state.copyWith(
      scannerPauseReasons: updatedReasons,
      scannerStatus: updatedReasons.isEmpty
          ? ScannerStatus.ready
          : ScannerStatus.paused,
    );
  }

  void toggleCameraCollapsed() {
    state = state.copyWith(isCameraCollapsed: !state.isCameraCollapsed);
  }

  void setCameraAvailable(bool available) {
    state = state.copyWith(
      isCameraAvailable: available,
      scannerStatus: available
          ? ScannerStatus.ready
          : ScannerStatus.cameraUnavailable,
    );
  }

  void resetScanner() {
    state = state.copyWith(
      generation: state.generation + 1,
      currentSession: () => null,
      scannerPauseReasons: const {},
      scannerStatus: ScannerStatus.ready,
      isCameraAvailable: true,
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
