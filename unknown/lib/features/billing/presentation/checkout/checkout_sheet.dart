import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/features/billing/presentation/bill_labels.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/billing/application/billing_workspace_controller.dart';
import 'package:unknown/features/billing/application/checkout_controller.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';
import 'package:unknown/features/billing/presentation/checkout/cash_checkout_view.dart';
import 'package:unknown/features/billing/presentation/checkout/checkout_success_view.dart';
import 'package:unknown/features/billing/presentation/checkout/credit_checkout_view.dart';
import 'package:unknown/features/billing/presentation/checkout/payment_selection_view.dart';
import 'package:unknown/features/billing/presentation/checkout/upi_checkout_view.dart';
import 'package:unknown/features/billing/presentation/checkout/upi_setup_sheet.dart';

const checkoutSheetKey = ValueKey('checkout-sheet');
const checkoutCloseKey = ValueKey('checkout-close');
const checkoutBackKey = ValueKey('checkout-back');
const checkoutRetryKey = ValueKey('checkout-retry');

/// Shows checkout. Resolves to the shortage when checkout was refused for
/// lack of stock, so the workspace can return the cashier to the draft.
Future<BillStockShortage?> showCheckoutSheet({
  required BuildContext context,
  ValueChanged<BuildContext>? onRouteBuilt,
}) {
  return showModalBottomSheet<BillStockShortage>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (routeContext) {
      onRouteBuilt?.call(routeContext);
      return const CheckoutSheet();
    },
  );
}

class CheckoutSheet extends ConsumerStatefulWidget {
  const CheckoutSheet({super.key});

  @override
  ConsumerState<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends ConsumerState<CheckoutSheet> {
  String _activeMethod = 'selection';

  @override
  Widget build(BuildContext context) {
    ref.listen<CheckoutState>(checkoutControllerProvider, (prev, next) {
      final shortage = next.stockShortage;
      final shortageBillId = next.shortageBillId;
      if (next.status == CheckoutStatus.stockShortage &&
          shortage != null &&
          shortageBillId != null &&
          mounted) {
        Navigator.of(context)
            .pop(BillStockShortage(billId: shortageBillId, shortage: shortage));
        return;
      }
      if (next.status == CheckoutStatus.closed &&
          next.errorMessage != null &&
          mounted) {
        Navigator.of(context).pop();
      }
    });

    final state = ref.watch(checkoutControllerProvider);
    final controller = ref.read(checkoutControllerProvider.notifier);
    final sessionState = ref.watch(sessionControllerProvider);
    final isOwner =
        sessionState is SessionReady && sessionState.selectedStore.isOwner;

    final bill = state.bill;
    if (bill == null) {
      return const SizedBox.shrink();
    }

    // Track active sub-view across submitting and recoverable failure
    if (state.status == CheckoutStatus.cashEditing) {
      _activeMethod = 'cash';
    } else if (state.status == CheckoutStatus.upiWaiting) {
      _activeMethod = 'upi';
    } else if (state.status == CheckoutStatus.creditEditing) {
      _activeMethod = 'credit';
    } else if (state.status == CheckoutStatus.selectingMethod) {
      _activeMethod = 'selection';
    }

    final isSuccess =
        state.status == CheckoutStatus.paidSuccess ||
        state.status == CheckoutStatus.creditSuccess;
    final isEditing =
        state.status == CheckoutStatus.cashEditing ||
        state.status == CheckoutStatus.upiWaiting ||
        state.status == CheckoutStatus.creditEditing ||
        state.status == CheckoutStatus.recoverableFailure;

    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: !state.isSubmitting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        if (!isSuccess &&
            ref.read(checkoutControllerProvider).status !=
                CheckoutStatus.closed) {
          controller.close();
        }
      },
      child: SafeArea(
        key: checkoutSheetKey,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Handle Bar
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.3,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Header
                    if (!isSuccess)
                      Row(
                        children: [
                          if (isEditing)
                            IconButton(
                              key: checkoutBackKey,
                              icon: const Icon(Icons.arrow_back),
                              onPressed: () {
                                controller.backToSelection();
                              },
                            )
                          else
                            const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  bill.displayName != null
                                      ? context.l10n.billingCheckoutBillTitle(
                                          bill.numberLabelFor(context.l10n),
                                          bill.displayName!,
                                        )
                                      : bill.numberLabelFor(context.l10n),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  context.l10n.billingCheckoutSummary(
                                    bill.lines.length,
                                    Money.fromPaise(bill.totalPaise).format(),
                                  ),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!state.isSubmitting)
                            IconButton(
                              key: checkoutCloseKey,
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                controller.close();
                                Navigator.of(context).pop();
                              },
                            ),
                        ],
                      ),
                  ],
                ),
              ),

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Recoverable failure banner
                      if (state.status ==
                          CheckoutStatus.recoverableFailure) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.wifi_off,
                                color: theme.colorScheme.onErrorContainer,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  state.errorMessage ??
                                      context
                                          .l10n
                                          .billingCheckoutNetworkUnavailable,
                                  style: TextStyle(
                                    color: theme.colorScheme.onErrorContainer,
                                  ),
                                ),
                              ),
                              TextButton(
                                key: checkoutRetryKey,
                                onPressed: controller.retry,
                                child: Text(context.l10n.billingRetry),
                              ),
                            ],
                          ),
                        ),
                      ],

                      // Animated content
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _buildBody(
                          context: context,
                          state: state,
                          controller: controller,
                          isOwner: isOwner,
                          billId: bill.id,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required CheckoutState state,
    required CheckoutController controller,
    required bool isOwner,
    required String billId,
  }) {
    if (state.status == CheckoutStatus.paidSuccess ||
        state.status == CheckoutStatus.creditSuccess) {
      return CheckoutSuccessView(
        key: const ValueKey('checkout-success-view'),
        state: state,
        onDoneNextBill: () async {
          controller.doneNextBill();
          await ref
              .read(billingWorkspaceControllerProvider.notifier)
              .handleBillCheckedOut(billId);
          if (context.mounted) Navigator.of(context).pop();
        },
        onClose: () async {
          controller.close();
          await ref
              .read(billingWorkspaceControllerProvider.notifier)
              .handleBillCheckedOut(billId);
          if (context.mounted) Navigator.of(context).pop();
        },
      );
    }

    if (_activeMethod == 'cash') {
      return CashCheckoutView(
        key: const ValueKey('cash-checkout-view'),
        state: state,
        onUpdateCash: controller.updateCashReceived,
        onSubmit: controller.submit,
      );
    }

    if (_activeMethod == 'upi') {
      return UpiCheckoutView(
        key: const ValueKey('upi-checkout-view'),
        state: state,
        onSubmit: controller.submit,
      );
    }

    if (_activeMethod == 'credit') {
      return CreditCheckoutView(
        key: const ValueKey('credit-checkout-view'),
        state: state,
        onUpdatePhone: controller.updateCreditPhone,
        onUpdateName: controller.updateCreditName,
        onUpdateDueDate: controller.updateCreditDueDate,
        onUpdateNote: controller.updateCreditNote,
        onSubmit: controller.submit,
      );
    }

    return PaymentSelectionView(
      key: const ValueKey('payment-selection-view'),
      state: state,
      isOwner: isOwner,
      onSelectCash: controller.selectCash,
      onSelectUpi: controller.selectUpi,
      onSelectCredit: controller.selectCredit,
      onSetupUpi: () async {
        final updated = await showUpiSetupSheet(
          context: context,
          initialProfile: state.paymentProfile,
        );
        if (updated != null) {
          controller.updatePaymentProfile(updated);
        }
      },
    );
  }
}
