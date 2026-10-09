import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/application/session_controller.dart';
import 'package:unknown/features/auth/presentation/initial_store_page.dart';
import 'package:unknown/features/auth/presentation/phone_sign_in_page.dart';
import 'package:unknown/features/auth/presentation/store_selection_page.dart';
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
      SessionNeedsInitialStore() => const InitialStorePage(),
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
        selectedStoreName: selectedStore.storeName,
        selectedStoreRole: selectedStore.role,
        hasMultipleStores: allStores.length > 1,
      ),
    };
  }
}

class _HomePage extends StatefulWidget {
  const _HomePage({
    required this.selectedStoreName,
    required this.selectedStoreRole,
    required this.hasMultipleStores,
  });

  final String selectedStoreName;
  final String selectedStoreRole;
  final bool hasMultipleStores;

  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
  var _selectedIndex = 0;

  static const _titles = ['Inventory', 'Billing'];

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_titles[_selectedIndex]),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        widget.selectedStoreRole.toUpperCase(),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
                  widget.selectedStoreName,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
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
                          builder: (_) =>
                              StoreSelectionPage(stores: session.allStores),
                        ),
                      );
                    }
                  } else if (value == 'sign_out') {
                    ref.read(sessionControllerProvider.notifier).signOut();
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
          body: _selectedIndex == 0
              ? const InventoryPage()
              : const BillingPage(),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() => _selectedIndex = index);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2),
                label: 'Inventory',
              ),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: 'Billing',
              ),
            ],
          ),
        );
      },
    );
  }
}
