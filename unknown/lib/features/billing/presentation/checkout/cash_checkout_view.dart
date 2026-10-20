import 'package:flutter/material.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/features/billing/application/checkout_state.dart';
import 'package:unknown/features/billing/domain/upi_payment.dart';

const cashTenderInputKey = ValueKey('cash-tender-input');
const confirmCashPaymentKey = ValueKey('confirm-cash-payment');

class CashCheckoutView extends StatefulWidget {
  const CashCheckoutView({
    required this.state,
    required this.onUpdateCash,
    required this.onSubmit,
    super.key,
  });

  final CheckoutState state;
  final ValueChanged<String> onUpdateCash;
  final VoidCallback onSubmit;

  @override
  State<CashCheckoutView> createState() => _CashCheckoutViewState();
}

class _CashCheckoutViewState extends State<CashCheckoutView> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.state.cashInput);
  }

  @override
  void didUpdateWidget(covariant CashCheckoutView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.cashInput != _controller.text &&
        !_controller.value.isComposingRangeValid) {
      _controller.text = widget.state.cashInput;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bill = widget.state.bill;
    if (bill == null) return const SizedBox.shrink();

    final totalPaise = bill.totalPaise;
    final totalStr = Money.fromPaise(totalPaise).format();
    final suggestions = calculateCashSuggestions(totalPaise);

    final changePaise = widget.state.changeDuePaise;
    final changeStr = Money.fromPaise(changePaise).format();
    final isLow = !widget.state.isCashValid;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Total Reference
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  context.l10n.billingCashTotalDue,
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  totalStr,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Cash Tendered Input
          TextField(
            key: cashTenderInputKey,
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: widget.onUpdateCash,
            decoration: InputDecoration(
              labelText: context.l10n.billingCashReceivedLabel,
              prefixText: '₹ ',
              border: const OutlineInputBorder(),
              errorText: isLow ? context.l10n.billingCashTooLow : null,
            ),
          ),
          const SizedBox(height: 14),

          // Quick Denomination Suggestions
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final sug in suggestions)
                ActionChip(
                  key: ValueKey('cash-suggestion-$sug'),
                  label: Text(
                    sug == totalPaise
                        ? context.l10n.billingCashExact(totalStr)
                        : Money.fromPaise(sug).format(),
                  ),
                  onPressed: () {
                    final rupeesStr = (sug / 100).toStringAsFixed(2);
                    _controller.text = rupeesStr;
                    widget.onUpdateCash(rupeesStr);
                  },
                ),
            ],
          ),
          const SizedBox(height: 20),

          // Change Due Display
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isLow
                  ? theme.colorScheme.errorContainer.withValues(alpha: 0.3)
                  : theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isLow
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  changePaise > 0
                      ? context.l10n.billingCashChangeToReturn
                      : (isLow
                            ? context.l10n.billingCashShortfall
                            : context.l10n.billingCashChange),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  changePaise > 0
                      ? changeStr
                      : (isLow
                            ? Money.fromPaise(
                                totalPaise - widget.state.cashTenderedPaise,
                              ).format()
                            : context.l10n.billingCashExactChange(
                                Money.fromPaise(0).format(),
                              )),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isLow
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),

          if (widget.state.errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              widget.state.errorMessage!,
              style: TextStyle(color: theme.colorScheme.error),
              textAlign: TextAlign.center,
            ),
          ],

          const SizedBox(height: 24),

          // Primary Confirmation Button
          FilledButton.icon(
            key: confirmCashPaymentKey,
            onPressed: widget.state.isCashValid && !widget.state.isSubmitting
                ? widget.onSubmit
                : null,
            icon: widget.state.isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle_outline),
            label: Text(
              widget.state.isSubmitting
                  ? context.l10n.billingProcessing
                  : context.l10n.billingCompleteCashPayment,
            ),
          ),
        ],
      ),
    );
  }
}
