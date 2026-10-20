import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/errors/error_messages.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:uuid/uuid.dart';

const joinCodeTextKey = ValueKey('join-code-text');
const copyJoinCodeButtonKey = ValueKey('copy-join-code');
const pendingRequestsSectionKey = ValueKey('pending-requests-section');
const activeStaffSectionKey = ValueKey('active-staff-section');
const suspendedStaffSectionKey = ValueKey('suspended-staff-section');
const confirmApprovalButtonKey = ValueKey('confirm-approval');
const confirmRoleUpdateButtonKey = ValueKey('confirm-role-update');

ValueKey<String> approveRequestButtonKey(String id) =>
    ValueKey('approve-request-$id');
ValueKey<String> rejectRequestButtonKey(String id) =>
    ValueKey('reject-request-$id');
ValueKey<String> editRolesButtonKey(String id) => ValueKey('edit-roles-$id');
ValueKey<String> suspendStaffButtonKey(String id) =>
    ValueKey('suspend-staff-$id');
ValueKey<String> reactivateStaffButtonKey(String id) =>
    ValueKey('reactivate-staff-$id');
ValueKey<String> roleCheckboxKey(String role) =>
    ValueKey('role-checkbox-$role');

class UsersPage extends ConsumerStatefulWidget {
  const UsersPage({super.key});

  @override
  ConsumerState<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends ConsumerState<UsersPage> {
  final Uuid _uuid = const Uuid();

  String? _joinCode;
  List<StoreAccessRequestItem>? _accessRequests;
  List<StaffMembershipItem>? _memberships;
  bool _isLoading = true;
  String? _errorMessage;
  final Set<String> _inFlightActions = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final repo = ref.read(storeUsersRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.getJoinCode(),
        repo.listAccessRequests(status: 'pending'),
        repo.listMemberships(),
      ]);

      if (mounted) {
        setState(() {
          _joinCode = results[0] as String;
          _accessRequests = results[1] as List<StoreAccessRequestItem>;
          _memberships = results[2] as List<StaffMembershipItem>;
          _isLoading = false;
        });
      }
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = userMessageFor(context.l10n, e);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = userMessageForError(context.l10n, e);
          _isLoading = false;
        });
      }
    }
  }

  void _showNetworkFailure(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  Future<void> _approve(StoreAccessRequestItem req) async {
    final selectedRoles = <String>{'inventory'};

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(ctx.l10n.authApproveTitle(req.displayName)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ctx.l10n.authSelectRolesToAssign),
                const SizedBox(height: 12),
                CheckboxListTile(
                  key: roleCheckboxKey('inventory'),
                  title: Text(ctx.l10n.authRoleInventoryManager),
                  subtitle: Text(ctx.l10n.authRoleInventoryManagerDesc),
                  value: selectedRoles.contains('inventory'),
                  onChanged: (val) {
                    setDialogState(() {
                      if (val == true) {
                        selectedRoles.add('inventory');
                      } else {
                        selectedRoles.remove('inventory');
                      }
                    });
                  },
                ),
                CheckboxListTile(
                  key: roleCheckboxKey('cashier'),
                  title: Text(ctx.l10n.authRoleCashier),
                  subtitle: Text(ctx.l10n.authRoleCashierDesc),
                  value: selectedRoles.contains('cashier'),
                  onChanged: (val) {
                    setDialogState(() {
                      if (val == true) {
                        selectedRoles.add('cashier');
                      } else {
                        selectedRoles.remove('cashier');
                      }
                    });
                  },
                ),
                if (selectedRoles.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 16),
                    child: Text(
                      ctx.l10n.authRoleRequired,
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(ctx.l10n.authCancel),
              ),
              FilledButton(
                key: confirmApprovalButtonKey,
                onPressed: selectedRoles.isEmpty
                    ? null
                    : () => Navigator.of(ctx).pop(true),
                child: Text(ctx.l10n.authApprove),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true) return;

    final actionKey = 'approve-${req.id}';
    final idemKey = _uuid.v4();

    setState(() => _inFlightActions.add(actionKey));

    final repo = ref.read(storeUsersRepositoryProvider);
    try {
      await repo.approveAccessRequest(
        req.id,
        roleCodes: selectedRoles.toList(),
        version: req.version,
        idempotencyKey: idemKey,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.authApproved(req.displayName))),
        );
      }
    } on NetworkUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedApprove(req.displayName),
        );
      }
    } on ServerUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedApprove(req.displayName),
        );
      }
    } on AppException catch (e) {
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessageFor(context.l10n, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _inFlightActions.remove(actionKey));
    }
  }

  Future<void> _reject(StoreAccessRequestItem req) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.authRejectTitle),
        content: Text(
          ctx.l10n.authRejectBody(req.displayName, req.phoneNumber),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(ctx.l10n.authCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(ctx.l10n.authReject),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final actionKey = 'reject-${req.id}';
    final idemKey = _uuid.v4();

    setState(() => _inFlightActions.add(actionKey));

    final repo = ref.read(storeUsersRepositoryProvider);
    try {
      await repo.rejectAccessRequest(
        req.id,
        version: req.version,
        idempotencyKey: idemKey,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.authRejected(req.displayName))),
        );
      }
    } on NetworkUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedReject(req.displayName),
        );
      }
    } on ServerUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedReject(req.displayName),
        );
      }
    } on AppException catch (e) {
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessageFor(context.l10n, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _inFlightActions.remove(actionKey));
    }
  }

  Future<void> _editRoles(StaffMembershipItem mem) async {
    final selectedRoles = Set<String>.from(mem.roles);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(ctx.l10n.authEditRolesTitle(mem.displayName)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ctx.l10n.authSelectAssignedRoles),
                const SizedBox(height: 12),
                CheckboxListTile(
                  key: roleCheckboxKey('inventory'),
                  title: Text(ctx.l10n.authRoleInventoryManager),
                  value: selectedRoles.contains('inventory'),
                  onChanged: (val) {
                    setDialogState(() {
                      if (val == true) {
                        selectedRoles.add('inventory');
                      } else {
                        selectedRoles.remove('inventory');
                      }
                    });
                  },
                ),
                CheckboxListTile(
                  key: roleCheckboxKey('cashier'),
                  title: Text(ctx.l10n.authRoleCashier),
                  value: selectedRoles.contains('cashier'),
                  onChanged: (val) {
                    setDialogState(() {
                      if (val == true) {
                        selectedRoles.add('cashier');
                      } else {
                        selectedRoles.remove('cashier');
                      }
                    });
                  },
                ),
                if (selectedRoles.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 16),
                    child: Text(
                      ctx.l10n.authActiveStaffRoleRequired,
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(ctx.l10n.authCancel),
              ),
              FilledButton(
                key: confirmRoleUpdateButtonKey,
                onPressed: selectedRoles.isEmpty
                    ? null
                    : () => Navigator.of(ctx).pop(true),
                child: Text(ctx.l10n.authSaveRoles),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true) return;

    final actionKey = 'edit-roles-${mem.id}';
    final idemKey = _uuid.v4();

    setState(() => _inFlightActions.add(actionKey));

    final repo = ref.read(storeUsersRepositoryProvider);
    try {
      await repo.updateMembership(
        mem.id,
        roleCodes: selectedRoles.toList(),
        version: mem.version,
        idempotencyKey: idemKey,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.authRolesUpdated(mem.displayName)),
          ),
        );
      }
    } on NetworkUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedUpdateRoles(mem.displayName),
        );
      }
    } on ServerUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedUpdateRoles(mem.displayName),
        );
      }
    } on AppException catch (e) {
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessageFor(context.l10n, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _inFlightActions.remove(actionKey));
    }
  }

  Future<void> _suspend(StaffMembershipItem mem) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.authSuspendTitle),
        content: Text(ctx.l10n.authSuspendBody(mem.displayName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(ctx.l10n.authCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(ctx.l10n.authSuspend),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final actionKey = 'suspend-${mem.id}';
    final idemKey = _uuid.v4();

    setState(() => _inFlightActions.add(actionKey));

    final repo = ref.read(storeUsersRepositoryProvider);
    try {
      await repo.updateMembership(
        mem.id,
        status: 'suspended',
        version: mem.version,
        idempotencyKey: idemKey,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.authSuspended(mem.displayName))),
        );
      }
    } on NetworkUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedSuspend(mem.displayName),
        );
      }
    } on ServerUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedSuspend(mem.displayName),
        );
      }
    } on AppException catch (e) {
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessageFor(context.l10n, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _inFlightActions.remove(actionKey));
    }
  }

  Future<void> _reactivate(StaffMembershipItem mem) async {
    final actionKey = 'reactivate-${mem.id}';
    final idemKey = _uuid.v4();

    setState(() => _inFlightActions.add(actionKey));

    final repo = ref.read(storeUsersRepositoryProvider);
    try {
      await repo.updateMembership(
        mem.id,
        status: 'active',
        version: mem.version,
        idempotencyKey: idemKey,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.authReactivated(mem.displayName)),
          ),
        );
      }
    } on NetworkUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedReactivate(mem.displayName),
        );
      }
    } on ServerUnavailableException {
      if (mounted) {
        _showNetworkFailure(
          context.l10n.networkActionFailedReactivate(mem.displayName),
        );
      }
    } on AppException catch (e) {
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessageFor(context.l10n, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _inFlightActions.remove(actionKey));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: AppColors.error),
              const SizedBox(height: 12),
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadData,
                child: Text(context.l10n.authRetry),
              ),
            ],
          ),
        ),
      );
    }

    final activeStaff = (_memberships ?? [])
        .where((m) => !m.isOwner && m.isActive)
        .toList();
    final suspendedStaff = (_memberships ?? [])
        .where((m) => !m.isOwner && m.isSuspended)
        .toList();
    final pendingRequests = _accessRequests ?? [];

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Join Code Card
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: theme.colorScheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.key_rounded, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        context.l10n.authJoinCodeCardTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.l10n.authJoinCodeCardBody,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _joinCode ?? '------',
                          key: joinCodeTextKey,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 4,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.tonalIcon(
                        key: copyJoinCodeButtonKey,
                        onPressed: _joinCode == null
                            ? null
                            : () {
                                Clipboard.setData(
                                  ClipboardData(text: _joinCode!),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      context.l10n.authJoinCodeCopied,
                                    ),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.copy),
                        label: Text(context.l10n.authCopy),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // 2. Pending Requests Section
          Row(
            key: pendingRequestsSectionKey,
            children: [
              Text(
                context.l10n.authPendingRequests,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${pendingRequests.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (pendingRequests.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(context.l10n.authNoPendingRequests),
              ),
            )
          else
            ...pendingRequests.map((req) {
              final inFlight =
                  _inFlightActions.contains('approve-${req.id}') ||
                  _inFlightActions.contains('reject-${req.id}');
              return Card(
                child: ListTile(
                  title: Text(
                    req.displayName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    context.l10n.authRequestedLine(
                      req.phoneNumber,
                      req.requestedAt.toLocal().toString().split('.').first,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        key: rejectRequestButtonKey(req.id),
                        onPressed: inFlight ? null : () => _reject(req),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                        child: Text(context.l10n.authReject),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: approveRequestButtonKey(req.id),
                        onPressed: inFlight ? null : () => _approve(req),
                        child: inFlight
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(context.l10n.authApprove),
                      ),
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 24),

          // 3. Active Staff Section
          Row(
            key: activeStaffSectionKey,
            children: [
              Text(
                context.l10n.authActiveStaff,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${activeStaff.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (activeStaff.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(context.l10n.authNoActiveStaff),
              ),
            )
          else
            ...activeStaff.map((mem) {
              final inFlight =
                  _inFlightActions.contains('edit-roles-${mem.id}') ||
                  _inFlightActions.contains('suspend-${mem.id}');
              return Card(
                child: ListTile(
                  title: Text(
                    mem.displayName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mem.phoneNumber),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        children: mem.roles.map((r) {
                          return Chip(
                            label: Text(
                              r == 'inventory'
                                  ? context.l10n.authRoleInventory
                                  : context.l10n.authRoleCashier,
                              style: const TextStyle(fontSize: 11),
                            ),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: editRolesButtonKey(mem.id),
                        tooltip: context.l10n.authEditRolesTooltip,
                        icon: const Icon(Icons.manage_accounts_outlined),
                        onPressed: inFlight ? null : () => _editRoles(mem),
                      ),
                      IconButton(
                        key: suspendStaffButtonKey(mem.id),
                        tooltip: context.l10n.authSuspendTooltip,
                        icon: const Icon(Icons.block, color: AppColors.warning),
                        onPressed: inFlight ? null : () => _suspend(mem),
                      ),
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 24),

          // 4. Suspended Staff Section
          if (suspendedStaff.isNotEmpty) ...[
            Row(
              key: suspendedStaffSectionKey,
              children: [
                Text(
                  context.l10n.authSuspendedStaff,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.error,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${suspendedStaff.length}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...suspendedStaff.map((mem) {
              final inFlight = _inFlightActions.contains(
                'reactivate-${mem.id}',
              );
              return Card(
                color: AppColors.surfaceLow,
                child: ListTile(
                  title: Text(
                    mem.displayName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  subtitle: Text(
                    context.l10n.authPriorRolesLine(
                      mem.phoneNumber,
                      mem.roles
                          .map((r) => roleDisplayName(context.l10n, r))
                          .join(', '),
                    ),
                  ),
                  trailing: FilledButton.tonal(
                    key: reactivateStaffButtonKey(mem.id),
                    onPressed: inFlight ? null : () => _reactivate(mem),
                    child: inFlight
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(context.l10n.authReactivate),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
