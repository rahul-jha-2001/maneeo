import 'package:flutter/material.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/features/orders/domain/order.dart';

const paymentCashTabKey = ValueKey('payment-cash-tab');
const paymentUpiTabKey = ValueKey('payment-upi-tab');
const paymentCreditTabKey = ValueKey('payment-credit-tab');
const paymentCashFieldKey = ValueKey('payment-cash-field');
const paymentExactCashKey = ValueKey('payment-exact-cash');
const paymentChangeKey = ValueKey('payment-change');
const paymentUpiFieldKey = ValueKey('payment-upi-field');
const paymentConfirmKey = ValueKey('payment-confirm');

/// Asks how the customer paid; pops the chosen [Payment], or null if dismissed.
Future<Payment?> showPaymentSheet(
  BuildContext context, {
  required int totalPaise,
  required String customerName,
  required String customerPhone,
}) => showModalBottomSheet<Payment>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => PaymentSheet(
    totalPaise: totalPaise,
    customerName: customerName,
    customerPhone: customerPhone,
  ),
);

/// Rupees typed by the cashier to paise; null when empty or not a number.
int? parseRupeesToPaise(String input) {
  final value = double.tryParse(input.trim());
  if (value == null || value < 0 || !value.isFinite) return null;
  return (value * 100).round();
}

class PaymentSheet extends StatefulWidget {
  const PaymentSheet({
    super.key,
    required this.totalPaise,
    required this.customerName,
    required this.customerPhone,
  });

  final int totalPaise;
  final String customerName;
  final String customerPhone;

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  final _cash = TextEditingController();
  final _upi = TextEditingController();
  var _isCash = true;
  var _isCredit = false;

  @override
  void dispose() {
    _cash.dispose();
    _upi.dispose();
    super.dispose();
  }

  int? get _tendered => parseRupeesToPaise(_cash.text);

  void _useExactCash() {
    final total = widget.totalPaise;
    _cash.text = total % 100 == 0
        ? '${total ~/ 100}'
        : (total / 100).toStringAsFixed(2);
    setState(() {});
  }

  Payment? get _payment {
    if (_isCredit) return const CreditPayment();
    if (_isCash) {
      final tendered = _tendered;
      if (tendered == null || tendered < widget.totalPaise) return null;
      return CashPayment(amountTenderedPaise: tendered);
    }
    final reference = _upi.text.trim();
    if (reference.isEmpty || reference.length > 100) return null;
    return UpiPayment(reference: reference);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final tendered = _tendered;
    final payment = _payment;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.ordersPayTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  Money.fromPaise(widget.totalPaise).format(),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(l10n.ordersPayInFull)),
                ButtonSegment(
                  value: true,
                  label: Text(l10n.billingPayCredit, key: paymentCreditTabKey),
                ),
              ],
              selected: {_isCredit},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _isCredit = s.first),
            ),
            const SizedBox(height: 12),
            if (_isCredit) ...[
              Text(
                l10n.billingPayCreditHint,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              Text(
                widget.customerName,
                style: theme.textTheme.titleMedium,
              ),
              Text(
                widget.customerPhone,
                style: theme.textTheme.bodySmall,
              ),
            ] else ...[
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
                onSelectionChanged: (s) => setState(() => _isCash = s.first),
              ),
              const SizedBox(height: 12),
              if (_isCash) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    key: paymentExactCashKey,
                    onPressed: _useExactCash,
                    icon: const Icon(Icons.check_circle_outline),
                    label: Text(
                      l10n.billingCashExact(
                        Money.fromPaise(widget.totalPaise).format(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: paymentCashFieldKey,
                  controller: _cash,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.ordersPayTendered,
                    prefixText: '₹ ',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (tendered != null && tendered >= widget.totalPaise)
                  Padding(
                    key: paymentChangeKey,
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      l10n.ordersPayChange(
                        Money.fromPaise(tendered - widget.totalPaise).format(),
                      ),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
              ] else
                TextField(
                  key: paymentUpiFieldKey,
                  controller: _upi,
                  maxLength: 100,
                  decoration: InputDecoration(labelText: l10n.ordersPayReference),
                  onChanged: (_) => setState(() {}),
                ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              key: paymentConfirmKey,
              onPressed: payment == null
                  ? null
                  : () => Navigator.of(context).pop(payment),
              child: Text(
                _isCredit
                    ? l10n.billingSaveAsCredit(
                        Money.fromPaise(widget.totalPaise).format(),
                      )
                    : l10n.ordersRecordPayment,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
