import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/l10n/l10n_context.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/auth/domain/store_type.dart';

const refreshPendingRequestsButtonKey = ValueKey('refresh-pending-requests');
const createStoreFromPendingButtonKey = ValueKey('create-store-from-pending');

class PendingApprovalPage extends ConsumerWidget {
  const PendingApprovalPage({
    super.key,
    required this.user,
    required this.pendingRequests,
  });

  final UserProfile user;
  final List<PendingAccessRequestSummary> pendingRequests;

  void _showCreateStoreDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.authCreateStoreDialogTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: ctx.l10n.authStoreNameDialogLabel,
            hintText: ctx.l10n.authStoreNameDialogHint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.l10n.authCancel),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                Navigator.of(ctx).pop();
                ref
                    .read(sessionControllerProvider.notifier)
                    .createStore(name, StoreType.generalRetail);
              }
            },
            child: Text(ctx.l10n.authCreate),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sessionState = ref.watch(sessionControllerProvider);
    final isRefreshing =
        sessionState is SessionPendingApproval && sessionState.isRefreshing;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.authPendingTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: context.l10n.authSignOutCaps,
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.hourglass_top_rounded,
                    size: 64,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.l10n.authPendingHeading,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.l10n.authPendingBody,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (pendingRequests.isNotEmpty) ...[
                    ...pendingRequests.map((req) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.store_outlined),
                          ),
                          title: Text(
                            req.storeName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            context.l10n.authPendingStatusLine(
                              accessRequestStatusLabel(
                                context.l10n,
                                req.status,
                              ),
                              req.requestedAt
                                  .toLocal()
                                  .toString()
                                  .split('.')
                                  .first,
                            ),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.tertiaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              accessRequestStatusLabel(
                                context.l10n,
                                req.status,
                              ),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onTertiaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                  ],
                  FilledButton.icon(
                    key: refreshPendingRequestsButtonKey,
                    onPressed: isRefreshing
                        ? null
                        : () => ref
                              .read(sessionControllerProvider.notifier)
                              .refreshPendingRequests(),
                    icon: isRefreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: Text(context.l10n.authRefreshStatus),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: createStoreFromPendingButtonKey,
                    onPressed: () => _showCreateStoreDialog(context, ref),
                    icon: const Icon(Icons.add_business_outlined),
                    label: Text(context.l10n.authCreateOwnStore),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: () =>
                        ref.read(sessionControllerProvider.notifier).signOut(),
                    icon: const Icon(Icons.logout),
                    label: Text(context.l10n.authSignOutCaps),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
