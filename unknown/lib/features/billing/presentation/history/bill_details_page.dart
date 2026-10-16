import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/money.dart';
import 'package:unknown/core/presentation/workspace_page.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/billing/presentation/history/bill_line_history_tile.dart';

const billDetailsLoadingKey = ValueKey('bill-details-loading');
const billDetailsErrorKey = ValueKey('bill-details-error');
const billDetailsRetryKey = ValueKey('bill-details-retry');
const billDetailsTotalKey = ValueKey('bill-details-total');

/// Read-only historical bill snapshot, shared by the Bills workspace and a
/// customer's bill history.
///
/// It reads only [BillingRepository.getById]; historical lines are rendered
/// from the bill-line snapshots and the live product catalog is never touched.
/// [initialBill] shows an immediate cached snapshot while the fresh one loads.
class BillDetailsPage extends ConsumerStatefulWidget {
  const BillDetailsPage({required this.billId, this.initialBill, super.key});

  final String billId;
  final Bill? initialBill;

  @override
  ConsumerState<BillDetailsPage> createState() => _BillDetailsPageState();
}

class _BillDetailsPageState extends ConsumerState<BillDetailsPage> {
  Bill? _bill;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _bill = widget.initialBill;
    _isLoading = _bill == null;
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final bill = await ref
          .read(billingRepositoryProvider)
          .getById(widget.billId);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (bill != null) {
          _bill = bill;
          _errorMessage = null;
        } else if (_bill == null) {
          _errorMessage = 'This bill could not be found.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (_bill == null) {
          _errorMessage = error is AppException
              ? error.message
              : 'Could not load this bill.';
        }
      });
    }
  }

  void _retry() {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final bill = _bill;
    return Scaffold(
      backgroundColor: WorkspacePage.backgroundColor,
      appBar: AppBar(
        title: Text(bill == null ? 'Bill' : 'Bill #${bill.number}'),
      ),
      body: SafeArea(top: false, child: _buildBody(bill)),
    );
  }

  Widget _buildBody(Bill? bill) {
    if (bill != null) return _BillDetailsBody(bill: bill);
    if (_isLoading) {
      return const Center(
        key: billDetailsLoadingKey,
        child: CircularProgressIndicator(),
      );
    }
    return _BillDetailsError(
      message: _errorMessage ?? 'This bill could not be found.',
      onRetry: _retry,
    );
  }
}

class _BillDetailsBody extends StatelessWidget {
  const _BillDetailsBody({required this.bill});

  final Bill bill;

  @override
  Widget build(BuildContext context) {
    final settlement = bill.settlement;
    final customer = bill.customer;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        _AmountHeader(bill: bill),
        if (customer != null) ...[
          const SizedBox(height: 12),
          _DetailCard(
            title: 'Customer',
            children: [
              _DetailRow(label: 'Name', value: customer.displayName),
              _DetailRow(label: 'Phone', value: customer.phoneNumber),
            ],
          ),
        ],
        if (settlement != null) ...[
          const SizedBox(height: 12),
          _SettlementCard(settlement: settlement, bill: bill),
        ],
        const SizedBox(height: 12),
        _ItemsCard(bill: bill),
      ],
    );
  }
}

class _AmountHeader extends StatelessWidget {
  const _AmountHeader({required this.bill});

  final Bill bill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = bill.displayName?.trim();
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bill #${bill.number}',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (name != null && name.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(name, style: theme.textTheme.titleSmall),
          ],
          const SizedBox(height: 10),
          Text(
            'Total due',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            Money.fromPaise(bill.totalPaise).format(),
            key: billDetailsTotalKey,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _BillStatusBadge(status: bill.status),
          ),
          const SizedBox(height: 12),
          _DetailRow(label: 'Created', value: _formatDateTime(bill.createdAt)),
          if (bill.completedAt != null)
            _DetailRow(
              label: 'Completed',
              value: _formatDateTime(bill.completedAt!),
            ),
        ],
      ),
    );
  }
}

class _SettlementCard extends StatelessWidget {
  const _SettlementCard({required this.settlement, required this.bill});

  final BillSettlement settlement;
  final Bill bill;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      Align(
        alignment: Alignment.centerLeft,
        child: _SettlementStatusBadge(status: settlement.status),
      ),
      const SizedBox(height: 8),
      _DetailRow(label: 'Method', value: _methodLabel(settlement.method)),
    ];

    switch (settlement.method) {
      case SettlementMethod.cash:
        rows
          ..add(
            _DetailRow(
              label: 'Tendered',
              value: Money.fromPaise(settlement.amountTenderedPaise).format(),
            ),
          )
          ..add(
            _DetailRow(
              label: 'Change',
              value: Money.fromPaise(settlement.changeDuePaise).format(),
            ),
          );
      case SettlementMethod.upi:
        final reference = settlement.upiReference?.trim();
        if (reference != null && reference.isNotEmpty) {
          rows.add(_DetailRow(label: 'Reference', value: reference));
        }
      case SettlementMethod.credit:
        if (settlement.creditDueDate != null) {
          rows.add(
            _DetailRow(
              label: 'Due date',
              value: _formatDate(settlement.creditDueDate!),
            ),
          );
        }
        final note = settlement.note?.trim();
        if (note != null && note.isNotEmpty) {
          rows.add(_DetailRow(label: 'Note', value: note));
        }
    }

    return _DetailCard(title: 'Payment', children: rows);
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.bill});

  final Bill bill;

  @override
  Widget build(BuildContext context) {
    if (bill.lines.isEmpty) {
      return _DetailCard(
        title: 'Items',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No items on this bill.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }

    return _DetailCard(
      title: 'Items (${bill.lines.length})',
      children: [
        for (final line in bill.lines) BillLineHistoryTile(line: line),
        const Divider(height: 24),
        _DetailRow(
          label: 'Total due',
          value: Money.fromPaise(bill.totalPaise).format(),
        ),
      ],
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BillStatusBadge extends StatelessWidget {
  const _BillStatusBadge({required this.status});

  final BillStatus status;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      BillStatus.draft => const _StatusBadge(
        label: 'Draft',
        icon: Icons.edit_note,
        background: AppColors.warningContainer,
        foreground: AppColors.warning,
      ),
      BillStatus.completed => const _StatusBadge(
        label: 'Completed',
        icon: Icons.check_circle,
        background: AppColors.successContainer,
        foreground: AppColors.success,
      ),
      BillStatus.cancelled => const _StatusBadge(
        label: 'Cancelled',
        icon: Icons.cancel,
        background: AppColors.errorContainer,
        foreground: AppColors.error,
      ),
    };
  }
}

class _SettlementStatusBadge extends StatelessWidget {
  const _SettlementStatusBadge({required this.status});

  final SettlementStatus status;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      SettlementStatus.paid => const _StatusBadge(
        label: 'Paid',
        icon: Icons.check_circle_outline,
        background: AppColors.successContainer,
        foreground: AppColors.success,
      ),
      SettlementStatus.outstanding => const _StatusBadge(
        label: 'Outstanding',
        icon: Icons.schedule,
        background: AppColors.warningContainer,
        foreground: AppColors.warning,
      ),
    };
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BillDetailsError extends StatelessWidget {
  const _BillDetailsError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: billDetailsErrorKey,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: billDetailsRetryKey,
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

String _methodLabel(SettlementMethod method) => switch (method) {
  SettlementMethod.cash => 'Cash',
  SettlementMethod.upi => 'UPI',
  SettlementMethod.credit => 'Credit',
};

String _formatDate(DateTime value) => DateFormat('d MMM yyyy').format(value);

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  return '${DateFormat('d MMM yyyy').format(local)}, '
      '${DateFormat('h:mm a').format(local)}';
}
