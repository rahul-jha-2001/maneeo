import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/models/money.dart';
import 'package:maneeo/features/billing/application/checkout_state.dart';

const creditPhoneInputKey = ValueKey('credit-phone-input');
const creditNameInputKey = ValueKey('credit-name-input');
const creditDueDateKey = ValueKey('credit-due-date');
const creditNoteInputKey = ValueKey('credit-note-input');
const confirmCreditPaymentKey = ValueKey('confirm-credit-payment');

class CreditCheckoutView extends StatefulWidget {
  const CreditCheckoutView({
    required this.state,
    required this.onUpdatePhone,
    required this.onUpdateName,
    required this.onUpdateDueDate,
    required this.onUpdateNote,
    required this.onSubmit,
    this.totalPaiseOverride,
    this.customerReadOnly = false,
    this.showAmountSummary = true,
    super.key,
  });

  final CheckoutState state;
  final ValueChanged<String> onUpdatePhone;
  final ValueChanged<String> onUpdateName;
  final ValueChanged<DateTime?> onUpdateDueDate;
  final ValueChanged<String> onUpdateNote;
  final VoidCallback onSubmit;
  final int? totalPaiseOverride;
  final bool customerReadOnly;
  final bool showAmountSummary;

  @override
  State<CreditCheckoutView> createState() => _CreditCheckoutViewState();
}

class _CreditCheckoutViewState extends State<CreditCheckoutView> {
  late final TextEditingController _phoneController;
  late final TextEditingController _nameController;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.state.creditPhone);
    _nameController = TextEditingController(text: widget.state.creditName);
    _noteController = TextEditingController(text: widget.state.creditNote);
  }

  @override
  void didUpdateWidget(covariant CreditCheckoutView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.creditPhone != _phoneController.text &&
        !_phoneController.value.isComposingRangeValid) {
      _phoneController.text = widget.state.creditPhone;
    }
    if (widget.state.creditName != _nameController.text &&
        !_nameController.value.isComposingRangeValid) {
      _nameController.text = widget.state.creditName;
    }
    if (widget.state.creditNote != _noteController.text &&
        !_noteController.value.isComposingRangeValid) {
      _noteController.text = widget.state.creditNote;
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _nameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate:
          widget.state.creditDueDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      widget.onUpdateDueDate(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bill = widget.state.bill;
    if (bill == null && widget.totalPaiseOverride == null) {
      return const SizedBox.shrink();
    }

    final totalStr = Money.fromPaise(
      widget.totalPaiseOverride ?? bill!.totalPaise,
    ).format();
    final matched = widget.state.matchedCustomer;
    final isLookingUp = widget.state.isCustomerLookupInProgress;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showAmountSummary) ...[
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
                    context.l10n.billingCreditAmount,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    totalStr,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Phone Field (First)
          TextField(
            key: creditPhoneInputKey,
            controller: _phoneController,
            autofocus: !widget.customerReadOnly,
            readOnly: widget.customerReadOnly,
            keyboardType: TextInputType.phone,
            onChanged: widget.onUpdatePhone,
            decoration: InputDecoration(
              labelText: context.l10n.billingCreditPhoneLabel,
              hintText: context.l10n.billingCreditPhoneHint,
              prefixText: '+91 ',
              prefixIcon: const Icon(Icons.phone),
              border: const OutlineInputBorder(),
              suffixIcon: isLookingUp
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (matched != null
                        ? Icon(
                            Icons.check_circle,
                            color: theme.colorScheme.tertiary,
                          )
                        : null),
            ),
          ),

          if (matched != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.person, size: 16, color: theme.colorScheme.tertiary),
                const SizedBox(width: 6),
                Text(
                  context.l10n.billingCreditExistingCustomer(
                    matched.displayName,
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.tertiary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 14),

          // Name Field
          TextField(
            key: creditNameInputKey,
            controller: _nameController,
            readOnly: widget.customerReadOnly,
            onChanged: widget.onUpdateName,
            decoration: InputDecoration(
              labelText: context.l10n.billingCreditNameLabel,
              hintText: context.l10n.billingCreditNameHint,
              prefixIcon: const Icon(Icons.person_outline),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),

          // Due Date Field (Optional)
          InkWell(
            key: creditDueDateKey,
            onTap: _pickDueDate,
            borderRadius: BorderRadius.circular(8),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: context.l10n.billingCreditDueLabel,
                prefixIcon: const Icon(Icons.calendar_today),
                border: const OutlineInputBorder(),
                suffixIcon: widget.state.creditDueDate != null
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => widget.onUpdateDueDate(null),
                      )
                    : null,
              ),
              child: Text(
                widget.state.creditDueDate != null
                    ? DateFormat('d MMM yyyy')
                          .format(widget.state.creditDueDate!)
                    : context.l10n.billingCreditDueSelect,
                style: TextStyle(
                  color: widget.state.creditDueDate != null
                      ? theme.colorScheme.onSurface
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Note Field (Optional)
          TextField(
            key: creditNoteInputKey,
            controller: _noteController,
            onChanged: widget.onUpdateNote,
            decoration: InputDecoration(
              labelText: context.l10n.billingCreditNoteLabel,
              hintText: context.l10n.billingCreditNoteHint,
              prefixIcon: const Icon(Icons.note_alt_outlined),
              border: const OutlineInputBorder(),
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

          // Primary Save Action
          FilledButton.icon(
            key: confirmCreditPaymentKey,
            onPressed: widget.state.isCreditValid && !widget.state.isSubmitting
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
                : const Icon(Icons.bookmark_added),
            label: Text(
              widget.state.isSubmitting
                  ? context.l10n.billingSaving
                  : context.l10n.billingSaveAsCredit(totalStr),
            ),
          ),
        ],
      ),
    );
  }
}
