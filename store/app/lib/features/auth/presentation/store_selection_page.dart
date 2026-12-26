import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';

class StoreSelectionPage extends ConsumerWidget {
  const StoreSelectionPage({super.key, required this.stores});

  final List<StoreMembershipSummary> stores;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.authSelectStoreTitle),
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              itemCount: stores.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final store = stores[index];
                return Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: theme.colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Icon(
                        Icons.store,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    title: Text(
                      store.storeName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      context.l10n.authRoleLine(
                        roleDisplayName(context.l10n, store.role),
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final navigator = Navigator.of(context);
                      final failedMessage = context.l10n.authSwitchStoreFailed;
                      try {
                        await ref
                            .read(sessionControllerProvider.notifier)
                            .selectStore(store.storeId);
                      } catch (_) {
                        messenger.showSnackBar(
                          SnackBar(content: Text(failedMessage)),
                        );
                        return;
                      }
                      // Pages opened before the switch (profile, store details)
                      // still show the old store, so return to the home screen.
                      navigator.popUntil((route) => route.isFirst);
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
