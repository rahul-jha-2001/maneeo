import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/billing/application/checkout_state.dart';
import 'package:maneeo/features/billing/domain/bill.dart';
import 'package:maneeo/features/billing/domain/payment_profile.dart';
import 'package:maneeo/features/billing/domain/upi_payment.dart';
import 'package:maneeo/features/billing/presentation/checkout/credit_checkout_view.dart';
import 'package:maneeo/features/orders/domain/order.dart';

const paymentCashTabKey = ValueKey('payment-cash-tab');
const paymentUpiTabKey = ValueKey('payment-upi-tab');
const paymentCreditTabKey = ValueKey('payment-credit-tab');
const paymentQrKey = ValueKey('payment-qr');
const paymentConfirmKey = ValueKey('payment-confirm');

Future<Payment?> showPaymentSheet(
  BuildContext context, {
  required int orderNumber,
  required String customerId,
  required int totalPaise,
  required String customerName,
  required String customerPhone,
}) => showModalBottomSheet<Payment>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => PaymentSheet(
    orderNumber: orderNumber,
    customerId: customerId,
    totalPaise: totalPaise,
    customerName: customerName,
    customerPhone: customerPhone,
  ),
);

class PaymentSheet extends ConsumerStatefulWidget {
  const PaymentSheet({
    super.key,
    required this.orderNumber,
    required this.customerId,
    required this.totalPaise,
    required this.customerName,
    required this.customerPhone,
  });

  final int orderNumber;
  final String customerId;
  final int totalPaise;
  final String customerName;
  final String customerPhone;

  @override
  ConsumerState<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<PaymentSheet> {
  late final String _upiReference = generateUpiReference(
    widget.orderNumber,
    prefix: 'ORDER',
  );
  StorePaymentProfile? _profile;
  bool _loadingProfile = true;
  bool _isCash = true;
  bool _showCredit = false;
  DateTime? _creditDueDate;
  String _creditNote = '';

  String get _creditPhoneDisplay {
    final digits = widget.customerPhone.replaceAll(RegExp(r'\D'), '');
    return digits.length == 12 && digits.startsWith('91')
        ? digits.substring(2)
        : widget.customerPhone;
  }

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await ref
          .read(paymentProfileRepositoryProvider)
          .getProfile();
      if (mounted) setState(() => _profile = profile);
    } catch (_) {
      // Cash and credit remain available if the payment profile cannot load.
    } finally {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final amount = Money.fromPaise(widget.totalPaise).format();
    final profile = _profile;
    final upiReady = profile?.isConfigured ?? false;
    final creditState = CheckoutState(
      status: CheckoutStatus.creditEditing,
      creditPhone: _creditPhoneDisplay,
      creditName: widget.customerName,
      creditDueDate: _creditDueDate,
      creditNote: _creditNote,
      matchedCustomer: Customer(
        id: widget.customerId,
        phoneNumber: widget.customerPhone,
        displayName: widget.customerName,
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 +
            MediaQuery.paddingOf(context).bottom +
            MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (_showCredit)
                      IconButton(
                        onPressed: () => setState(() => _showCredit = false),
                        icon: const Icon(Icons.arrow_back),
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                      ),
                    Expanded(
                      child: Text(
                        _showCredit
                            ? l10n.billingPayCredit
                            : l10n.ordersPayTitle,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  l10n.ordersNumber(widget.orderNumber),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  amount,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                if (_showCredit)
                  CreditCheckoutView(
                    state: creditState,
                    totalPaiseOverride: widget.totalPaise,
                    customerReadOnly: true,
                    showAmountSummary: false,
                    onUpdatePhone: (_) {},
                    onUpdateName: (_) {},
                    onUpdateDueDate: (date) =>
                        setState(() => _creditDueDate = date),
                    onUpdateNote: (note) => setState(() => _creditNote = note),
                    onSubmit: () => Navigator.of(context).pop(
                      CreditPayment(
                        dueDate: _creditDueDate,
                        note: _creditNote.trim(),
                      ),
                    ),
                  )
                else ...[
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: true,
                        label: Text(l10n.ordersPayCash, key: paymentCashTabKey),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text(l10n.ordersPayUpi, key: paymentUpiTabKey),
                      ),
                    ],
                    selected: {_isCash},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) =>
                        setState(() => _isCash = selection.first),
                  ),
                  const SizedBox(height: 16),
                  if (_isCash)
                    Text(
                      l10n.ordersCashConfirmHint,
                      style: theme.textTheme.bodyMedium,
                    )
                  else if (_loadingProfile)
                    const Center(child: CircularProgressIndicator())
                  else if (!upiReady)
                    Text(
                      l10n.billingPayUpiNotAdded,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ) else ...[
                    Center(
                      child: Semantics(
                        label: l10n.billingUpiQrSemantic,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          color: Colors.white,
                          child: QrImageView(
                            key: paymentQrKey,
                            data: buildUpiPayload(
                              upiId: profile!.upiVpa!,
                              payeeName: profile.upiPayeeName!,
                              amountPaise: widget.totalPaise,
                              reference: _upiReference,
                              billNumber: widget.orderNumber,
                              transactionNote: 'Order ${widget.orderNumber}',
                            ),
                            version: QrVersions.auto,
                            size: 190,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(profile.upiPayeeName!, textAlign: TextAlign.center),
                    Text(profile.upiVpa!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    Text(
                      l10n.billingUpiVerify,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    key: paymentConfirmKey,
                    onPressed: _isCash || upiReady
                        ? () => Navigator.of(context).pop(
                            _isCash
                                ? CashPayment(
                                    amountTenderedPaise: widget.totalPaise,
                                  )
                                : UpiPayment(reference: _upiReference),
                          )
                        : null,
                    child: Text(
                      _isCash
                          ? l10n.ordersCashReceived(amount)
                          : l10n.billingUpiReceived(amount),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: paymentCreditTabKey,
                    onPressed: () => setState(() => _showCredit = true),
                    child: Text(l10n.ordersPayCreditAction),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
