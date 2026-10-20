import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/data/payment_profile_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/domain/checkout.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';
import 'package:unknown/features/billing/domain/phone_number.dart';
import 'package:unknown/features/billing/domain/upi_payment.dart';
import 'package:unknown/features/sync/domain/sync_models.dart';
import 'package:uuid/uuid.dart';

final checkoutControllerProvider =
    NotifierProvider<CheckoutController, CheckoutState>(CheckoutController.new);

class CheckoutController extends Notifier<CheckoutState> {
  CheckoutController({
    BillingRepository? billingRepository,
    CustomerRepository? customerRepository,
    PaymentProfileRepository? paymentProfileRepository,
    void Function(Set<SyncDataset> datasets)? invalidateDatasets,
    Uuid? uuid,
  }) : _injectedBillingRepo = billingRepository,
       _injectedCustomerRepo = customerRepository,
       _injectedProfileRepo = paymentProfileRepository,
       _injectedInvalidateDatasets = invalidateDatasets,
       _uuid = uuid ?? const Uuid();

  final BillingRepository? _injectedBillingRepo;
  final CustomerRepository? _injectedCustomerRepo;
  final PaymentProfileRepository? _injectedProfileRepo;
  final void Function(Set<SyncDataset> datasets)? _injectedInvalidateDatasets;
  final Uuid _uuid;

  /// Marks the device cache datasets a confirmed checkout affects as stale
  /// (spec §12.4). Resolved in [build] from the app graph unless injected.
  void Function(Set<SyncDataset> datasets)? _invalidateDatasets;

  BillingRepository get _billingRepo =>
      _injectedBillingRepo ?? ref.read(billingRepositoryProvider);
  CustomerRepository get _customerRepo =>
      _injectedCustomerRepo ?? ref.read(customerRepositoryProvider);
  PaymentProfileRepository get _profileRepo =>
      _injectedProfileRepo ?? ref.read(paymentProfileRepositoryProvider);

  final Map<String, String> _mutationKeys = {};
  Timer? _lookupDebounce;
  CheckoutStatus _lastEditableStatus = CheckoutStatus.selectingMethod;
  String? _lastPayloadKey;
  int _storeEpoch = 0;

  @override
  CheckoutState build() {
    ref.watch(selectedStoreIdProvider);
    _storeEpoch++;
    _lookupDebounce?.cancel();
    _mutationKeys.clear();
    _lastPayloadKey = null;
    _invalidateDatasets =
        _injectedInvalidateDatasets ??
        ref.read(syncDatasetInvalidationProvider);
    ref.onDispose(() {
      _lookupDebounce?.cancel();
    });
    return const CheckoutState();
  }

  ({int epoch, String? storeId}) _captureStoreOperation() =>
      (epoch: _storeEpoch, storeId: ref.read(selectedStoreIdProvider));

  bool _isCurrentStoreOperation(({int epoch, String? storeId}) operation) {
    return operation.epoch == _storeEpoch &&
        operation.storeId == ref.read(selectedStoreIdProvider);
  }

  Future<void> open(Bill bill) async {
    _lookupDebounce?.cancel();
    final operation = _captureStoreOperation();
    final total = bill.totalPaise;
    final totalRupeesStr = (total / 100).toStringAsFixed(2);
    final upiRef = generateUpiReference(bill.number ?? 0);

    state = CheckoutState(
      status: CheckoutStatus.selectingMethod,
      bill: bill,
      cashTenderedPaise: total,
      cashInput: totalRupeesStr,
      upiReference: upiRef,
      isProfileLoading: true,
    );

    try {
      final profile = await _profileRepo.getProfile();
      if (!_isCurrentStoreOperation(operation)) return;
      String upiPayload = '';
      if (profile.isConfigured) {
        upiPayload = buildUpiPayload(
          upiId: profile.upiVpa!,
          payeeName: profile.upiPayeeName!,
          amountPaise: total,
          reference: upiRef,
          billNumber: bill.number ?? 0,
        );
      }
      state = state.copyWith(
        paymentProfile: () => profile,
        upiPayload: upiPayload,
        isProfileLoading: false,
      );
    } catch (_) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(isProfileLoading: false);
    }
  }

  void selectCash() {
    _lastEditableStatus = CheckoutStatus.cashEditing;
    state = state.copyWith(
      status: CheckoutStatus.cashEditing,
      errorMessage: () => null,
    );
  }

  Future<void> selectUpi() async {
    _lastEditableStatus = CheckoutStatus.upiWaiting;
    state = state.copyWith(
      status: CheckoutStatus.upiWaiting,
      errorMessage: () => null,
    );
  }

  void backToSelection() {
    _lastEditableStatus = CheckoutStatus.selectingMethod;
    state = state.copyWith(
      status: CheckoutStatus.selectingMethod,
      errorMessage: () => null,
    );
  }

  void updatePaymentProfile(StorePaymentProfile profile) {
    final bill = state.bill;
    String upiPayload = '';
    if (bill != null && profile.isConfigured) {
      upiPayload = buildUpiPayload(
        upiId: profile.upiVpa!,
        payeeName: profile.upiPayeeName!,
        amountPaise: bill.totalPaise,
        reference: state.upiReference,
        billNumber: bill.number ?? 0,
      );
    }
    state = state.copyWith(
      paymentProfile: () => profile,
      upiPayload: upiPayload,
    );
  }

  void selectCredit() {
    _lastEditableStatus = CheckoutStatus.creditEditing;
    state = state.copyWith(
      status: CheckoutStatus.creditEditing,
      errorMessage: () => null,
    );
  }

  void updateCashReceived(String rupees) {
    final trimmed = rupees.trim();
    int paise = 0;
    if (trimmed.isNotEmpty) {
      final val = double.tryParse(trimmed);
      if (val != null) {
        paise = (val * 100).round();
      }
    }
    state = state.copyWith(
      status: CheckoutStatus.cashEditing,
      cashInput: rupees,
      cashTenderedPaise: paise,
      errorMessage: () => null,
    );
  }

  Future<void> updateCreditPhone(String input) async {
    _lookupDebounce?.cancel();
    state = state.copyWith(
      status: CheckoutStatus.creditEditing,
      creditPhone: input,
      errorMessage: () => null,
    );

    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10 ||
        (digits.length == 12 && digits.startsWith('91'))) {
      final operation = _captureStoreOperation();
      _lookupDebounce = Timer(const Duration(milliseconds: 300), () async {
        if (!_isCurrentStoreOperation(operation)) return;
        final normalized = normalizeIndianMobile(input);
        state = state.copyWith(isCustomerLookupInProgress: true);
        try {
          final customer = await _customerRepo.lookupByPhone(normalized);
          if (!_isCurrentStoreOperation(operation)) return;
          if (customer != null) {
            state = state.copyWith(
              matchedCustomer: () => customer,
              creditName: state.creditName.trim().isEmpty
                  ? customer.displayName
                  : state.creditName,
              isCustomerLookupInProgress: false,
            );
          } else {
            state = state.copyWith(
              matchedCustomer: () => null,
              isCustomerLookupInProgress: false,
            );
          }
        } catch (_) {
          if (!_isCurrentStoreOperation(operation)) return;
          state = state.copyWith(
            matchedCustomer: () => null,
            isCustomerLookupInProgress: false,
          );
        }
      });
    } else {
      state = state.copyWith(
        matchedCustomer: () => null,
        isCustomerLookupInProgress: false,
      );
    }
  }

  void updateCreditName(String input) {
    state = state.copyWith(
      status: CheckoutStatus.creditEditing,
      creditName: input,
      errorMessage: () => null,
    );
  }

  void updateCreditDueDate(DateTime? value) {
    state = state.copyWith(
      status: CheckoutStatus.creditEditing,
      creditDueDate: () => value,
      errorMessage: () => null,
    );
  }

  void updateCreditNote(String value) {
    state = state.copyWith(
      status: CheckoutStatus.creditEditing,
      creditNote: value,
      errorMessage: () => null,
    );
  }

  Future<void> submit() async {
    final bill = state.bill;
    if (bill == null) return;
    final operation = _captureStoreOperation();

    final CheckoutRequest request;
    final String payloadKey;

    switch (state.status) {
      case CheckoutStatus.cashEditing:
        if (!state.isCashValid) {
          state = state.copyWith(
            errorMessage: () =>
                'Cash received must be at least total bill amount',
          );
          return;
        }
        request = CashCheckoutRequest(
          amountTenderedPaise: state.cashTenderedPaise,
        );
        payloadKey =
            'cash-${bill.id}-${bill.version}-${state.cashTenderedPaise}';
        break;

      case CheckoutStatus.upiWaiting:
        request = UpiCheckoutRequest(upiReference: state.upiReference);
        payloadKey = 'upi-${bill.id}-${bill.version}-${state.upiReference}';
        break;

      case CheckoutStatus.creditEditing:
        if (!state.isCreditValid) {
          state = state.copyWith(
            errorMessage: () =>
                'Valid phone number and customer name are required',
          );
          return;
        }
        final normalizedPhone = normalizeIndianMobile(state.creditPhone);
        request = CreditCheckoutRequest(
          customer: CustomerInput(
            phoneNumber: normalizedPhone,
            displayName: state.creditName.trim(),
          ),
          creditDueDate: state.creditDueDate,
          note: state.creditNote.trim().isEmpty
              ? null
              : state.creditNote.trim(),
        );
        payloadKey =
            'credit-${bill.id}-${bill.version}-$normalizedPhone-${state.creditName.trim()}-${state.creditDueDate?.toIso8601String()}-${state.creditNote.trim()}';
        break;

      case CheckoutStatus.recoverableFailure:
        if (_lastPayloadKey != null) {
          return retry();
        }
        return;

      default:
        return;
    }

    _lastPayloadKey = payloadKey;
    final key = _mutationKeys[payloadKey] ?? _uuid.v4();
    _mutationKeys[payloadKey] = key;

    final previousStatus = state.status;
    state = state.copyWith(status: CheckoutStatus.submitting);

    try {
      final completed = await _billingRepo.checkout(
        billId: bill.id,
        billVersion: bill.version,
        request: request,
        idempotencyKey: key,
      );
      if (!_isCurrentStoreOperation(operation)) return;

      _mutationKeys.remove(payloadKey);
      _lastPayloadKey = null;

      final successStatus = previousStatus == CheckoutStatus.creditEditing
          ? CheckoutStatus.creditSuccess
          : CheckoutStatus.paidSuccess;
      final methodStr = previousStatus == CheckoutStatus.creditEditing
          ? 'credit'
          : (previousStatus == CheckoutStatus.upiWaiting ? 'upi' : 'cash');

      state = state.copyWith(
        status: successStatus,
        completedBill: () => completed,
        completedMethod: () => methodStr,
        errorMessage: () => null,
      );
      // The backend confirmed the sale, so stock versions/quantities moved.
      _invalidateDatasets?.call({SyncDataset.stock});
    } on DraftNotSynchronizedException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      // Keep the stable checkout key so a later retry after synchronization
      // cannot create a second checkout request.
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.message,
      );
    } on DraftOwnedByAnotherDeviceException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.message,
      );
    } on DraftOwnedByAnotherUserException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.message,
      );
    } on VersionConflictException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      _lastPayloadKey = null;
      state = state.copyWith(
        status: CheckoutStatus.closed,
        errorMessage: () => 'Bill changed. Review the new total.',
      );
    } on InsufficientStockException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      // The key is kept: the payload (bill id + version + amounts) is part of
      // the payload key, so any edit that changes it receives a new key.
      _lastPayloadKey = null;
      state = state.copyWith(
        status: CheckoutStatus.stockShortage,
        stockShortage: () => e.shortage,
        shortageBillId: () => bill.id,
        errorMessage: () => null,
      );
    } on NetworkUnavailableException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        status: CheckoutStatus.recoverableFailure,
        errorMessage: () => e.message,
      );
    } on AppException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      _lastPayloadKey = null;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.message,
      );
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      _lastPayloadKey = null;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.toString(),
      );
    }
  }

  Future<void> retry() async {
    final payloadKey = _lastPayloadKey;
    if (payloadKey == null) return;

    final bill = state.bill;
    if (bill == null) return;
    final operation = _captureStoreOperation();

    final key = _mutationKeys[payloadKey] ?? _uuid.v4();
    _mutationKeys[payloadKey] = key;

    final CheckoutRequest request;
    if (payloadKey.startsWith('cash-')) {
      request = CashCheckoutRequest(
        amountTenderedPaise: state.cashTenderedPaise,
      );
    } else if (payloadKey.startsWith('upi-')) {
      request = UpiCheckoutRequest(upiReference: state.upiReference);
    } else {
      final normalizedPhone = normalizeIndianMobile(state.creditPhone);
      request = CreditCheckoutRequest(
        customer: CustomerInput(
          phoneNumber: normalizedPhone,
          displayName: state.creditName.trim(),
        ),
        creditDueDate: state.creditDueDate,
        note: state.creditNote.trim().isEmpty ? null : state.creditNote.trim(),
      );
    }

    state = state.copyWith(status: CheckoutStatus.submitting);

    try {
      final completed = await _billingRepo.checkout(
        billId: bill.id,
        billVersion: bill.version,
        request: request,
        idempotencyKey: key,
      );
      if (!_isCurrentStoreOperation(operation)) return;

      _mutationKeys.remove(payloadKey);
      _lastPayloadKey = null;

      final successStatus = payloadKey.startsWith('credit-')
          ? CheckoutStatus.creditSuccess
          : CheckoutStatus.paidSuccess;
      final methodStr = payloadKey.startsWith('credit-')
          ? 'credit'
          : (payloadKey.startsWith('upi-') ? 'upi' : 'cash');

      state = state.copyWith(
        status: successStatus,
        completedBill: () => completed,
        completedMethod: () => methodStr,
        errorMessage: () => null,
      );
      // The backend confirmed the sale, so stock versions/quantities moved.
      _invalidateDatasets?.call({SyncDataset.stock});
    } on DraftNotSynchronizedException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.message,
      );
    } on DraftOwnedByAnotherDeviceException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.message,
      );
    } on DraftOwnedByAnotherUserException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.message,
      );
    } on VersionConflictException {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      _lastPayloadKey = null;
      state = state.copyWith(
        status: CheckoutStatus.closed,
        errorMessage: () => 'Bill changed. Review the new total.',
      );
    } on InsufficientStockException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      // The key is kept: the payload (bill id + version + amounts) is part of
      // the payload key, so any edit that changes it receives a new key.
      _lastPayloadKey = null;
      state = state.copyWith(
        status: CheckoutStatus.stockShortage,
        stockShortage: () => e.shortage,
        shortageBillId: () => bill.id,
        errorMessage: () => null,
      );
    } on NetworkUnavailableException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      state = state.copyWith(
        status: CheckoutStatus.recoverableFailure,
        errorMessage: () => e.message,
      );
    } on AppException catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      _lastPayloadKey = null;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.message,
      );
    } catch (e) {
      if (!_isCurrentStoreOperation(operation)) return;
      _mutationKeys.remove(payloadKey);
      _lastPayloadKey = null;
      state = state.copyWith(
        status: _lastEditableStatus,
        errorMessage: () => e.toString(),
      );
    }
  }

  void doneNextBill() {
    close();
  }

  void close() {
    _lookupDebounce?.cancel();
    state = const CheckoutState(status: CheckoutStatus.closed);
  }
}
