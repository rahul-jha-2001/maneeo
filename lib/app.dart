import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/auth/presentation/pending_approval_page.dart';
import 'package:unknown/features/auth/presentation/phone_sign_in_page.dart';
import 'package:unknown/features/auth/presentation/profile_setup_page.dart';
import 'package:unknown/features/auth/presentation/store_action_page.dart';
import 'package:unknown/features/auth/presentation/store_selection_page.dart';
import 'package:unknown/features/auth/presentation/users_page.dart';
import 'package:unknown/features/billing/presentation/billing_page.dart';
import 'package:unknown/features/inventory/presentation/inventory_page.dart';

class UnknownApp extends ConsumerWidget {
  const UnknownApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Retail Billing',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B6B52)),
        useMaterial3: true,
      ),
      home: const _AppRoot(),
    );
  }
}

class _AppRoot extends ConsumerWidget {
  const _AppRoot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionState = ref.watch(sessionControllerProvider);

    return switch (sessionState) {
      SessionInitializing() => const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Connecting to store...'),
            ],
          ),
        ),
      ),
      SessionSignedOut() => const PhoneSignInPage(),
      SessionNeedsProfile() => const ProfileSetupPage(),
      SessionNeedsStoreAction() => const StoreActionPage(),
      SessionPendingApproval(:final user, :final pendingRequests) =>
        PendingApprovalPage(user: user, pendingRequests: pendingRequests),
      SessionNeedsStoreSelection(:final stores) => StoreSelectionPage(
        stores: stores,
      ),
      SessionError(:final error) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  error.message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () =>
                      ref.read(sessionControllerProvider.notifier).bootstrap(),
                  child: const Text('Retry'),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () =>
                      ref.read(sessionControllerProvider.notifier).signOut(),
                  child: const Text('Sign Out'),
                ),
              ],
            ),
          ),
        ),
      ),
      SessionReady(:final selectedStore, :final allStores) => _HomePage(
        selectedStore: selectedStore,
        hasMultipleStores: allStores.length > 1,
      ),
    };
  }
}

class _AppDestination {
  const _AppDestination({
    required this.title,
    required this.icon,
    required this.selectedIcon,
    required this.page,
  });

  final String title;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
}

class _HomePage extends StatefulWidget {
  const _HomePage({
    required this.selectedStore,
    required this.hasMultipleStores,
  });

  final StoreMembershipSummary selectedStore;
  final bool hasMultipleStores;

  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
  var _selectedIndex = 0;

  List<_AppDestination> _getDestinations() {
    final store = widget.selectedStore;
    final destinations = <_AppDestination>[];

    if (store.can('inventory.read')) {
      destinations.add(
        const _AppDestination(
          title: 'Inventory',
          icon: Icons.inventory_2_outlined,
          selectedIcon: Icons.inventory_2,
          page: InventoryPage(),
        ),
      );
    }

    if (store.can('billing.read')) {
      destinations.add(
        _AppDestination(
          title: 'Billing',
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long,
          page: BillingPage(
            onNavigateWorkspace: (target) {
              final idx = destinations.indexWhere((d) => d.title == target);
              if (idx != -1) {
                setState(() {
                  _selectedIndex = idx;
                });
              }
            },
          ),
        ),
      );
    }

    if (store.can('store.users.manage')) {
      destinations.add(
        const _AppDestination(
          title: 'Users',
          icon: Icons.people_outline,
          selectedIcon: Icons.people,
          page: UsersPage(),
        ),
      );
    }

    return destinations;
  }

  int? _previousNonBillingIndex;

  @override
  Widget build(BuildContext context) {
    final destinations = _getDestinations();
    final effectiveIndex = destinations.isEmpty
        ? 0
        : (_selectedIndex >= destinations.length ? 0 : _selectedIndex);

    final isBillingActive =
        destinations.isNotEmpty &&
        destinations[effectiveIndex].title == 'Billing';

    return Consumer(
      builder: (context, ref, child) {
        return PopScope(
          canPop: !isBillingActive || _previousNonBillingIndex == null,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            if (isBillingActive && _previousNonBillingIndex != null) {
              setState(() {
                _selectedIndex = _previousNonBillingIndex!;
                _previousNonBillingIndex = null;
              });
            }
          },
          child: Scaffold(
            appBar: isBillingActive
                ? null
                : AppBar(
                    title: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (destinations.isNotEmpty)
                              Text(destinations[effectiveIndex].title)
                            else
                              const Text('Store'),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                widget.selectedStore.roleBadgeLabel,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onPrimaryContainer,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          widget.selectedStore.storeName,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                    actions: [
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert),
                        onSelected: (value) {
                          if (value == 'switch_store') {
                            final session = ref.read(sessionControllerProvider);
                            if (session is SessionReady) {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => StoreSelectionPage(
                                    stores: session.allStores,
                                  ),
                                ),
                              );
                            }
                          } else if (value == 'sign_out') {
                            ref
                                .read(sessionControllerProvider.notifier)
                                .signOut();
                          }
                        },
                        itemBuilder: (context) => [
                          if (widget.hasMultipleStores)
                            const PopupMenuItem(
                              value: 'switch_store',
                              child: Row(
                                children: [
                                  Icon(Icons.swap_horiz, size: 20),
                                  SizedBox(width: 8),
                                  Text('Switch Store'),
                                ],
                              ),
                            ),
                          const PopupMenuItem(
                            value: 'sign_out',
                            child: Row(
                              children: [
                                Icon(Icons.logout, size: 20),
                                SizedBox(width: 8),
                                Text('Sign Out'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
            body: destinations.isNotEmpty
                ? destinations[effectiveIndex].page
                : const Center(
                    child: Text(
                      'No features accessible with current permissions.',
                    ),
                  ),
            bottomNavigationBar: (!isBillingActive && destinations.length >= 2)
                ? NavigationBar(
                    selectedIndex: effectiveIndex,
                    onDestinationSelected: (index) {
                      setState(() {
                        if (!isBillingActive) {
                          _previousNonBillingIndex = _selectedIndex;
                        }
                        _selectedIndex = index;
                      });
                    },
                    destinations: destinations.map((d) {
                      return NavigationDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: d.title,
                      );
                    }).toList(),
                  )
                : null,
          ),
        );
      },
    );
  }
}
