import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:unknown/core/theme/app_colors.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';

const homeBillingCardKey = ValueKey('home-billing-card');
const homeBillsCardKey = ValueKey('home-bills-card');
const homeCustomersCardKey = ValueKey('home-customers-card');
const homeInventoryCardKey = ValueKey('home-inventory-card');
const homeStaffCardKey = ValueKey('home-staff-card');
const homeProfileMenuKey = ValueKey('home-profile-menu');

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.user,
    required this.selectedStore,
    required this.hasMultipleStores,
    required this.onOpenBilling,
    required this.onOpenBills,
    required this.onOpenCustomers,
    required this.onOpenInventory,
    required this.onOpenStaff,
    required this.onSwitchStore,
    required this.onSignOut,
    required this.onOpenPrivacyPolicy,
    required this.onDeleteAccount,
  });

  final UserProfile user;
  final StoreMembershipSummary selectedStore;
  final bool hasMultipleStores;
  final VoidCallback onOpenBilling;
  final VoidCallback onOpenBills;
  final VoidCallback onOpenCustomers;
  final VoidCallback onOpenInventory;
  final VoidCallback onOpenStaff;
  final VoidCallback onSwitchStore;
  final VoidCallback onSignOut;
  final VoidCallback onOpenPrivacyPolicy;
  final VoidCallback onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    final workspaces = <_WorkspaceDefinition>[
      if (selectedStore.can('billing.read'))
        _WorkspaceDefinition(
          key: homeBillingCardKey,
          title: 'Billing',
          description: 'Scan items and create a bill',
          asset: 'assets/illustrations/home/home_billing.png',
          color: AppColors.actionContainer,
          onTap: onOpenBilling,
          isHero: true,
        ),
      if (selectedStore.can('billing.read'))
        _WorkspaceDefinition(
          key: homeBillsCardKey,
          title: 'Bills',
          description: 'Past bills and payments',
          asset: 'assets/illustrations/home/home_billing.png',
          color: AppColors.successContainer,
          onTap: onOpenBills,
        ),
      if (selectedStore.can('billing.read'))
        _WorkspaceDefinition(
          key: homeCustomersCardKey,
          title: 'Customers',
          description: 'Credit balances and history',
          asset: 'assets/illustrations/home/home_billing.png',
          color: AppColors.warningContainer,
          onTap: onOpenCustomers,
        ),
      if (selectedStore.can('inventory.read'))
        _WorkspaceDefinition(
          key: homeInventoryCardKey,
          title: 'Inventory',
          description: 'Products and stock',
          asset: 'assets/illustrations/home/home_inventory.png',
          color: AppColors.copperContainer,
          onTap: onOpenInventory,
        ),
      if (selectedStore.can('store.users.manage'))
        _WorkspaceDefinition(
          key: homeStaffCardKey,
          title: 'Staff',
          description: 'Manage store access',
          asset: 'assets/illustrations/home/home_staff.png',
          color: AppColors.raised,
          onTap: onOpenStaff,
        ),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.canvas,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned(
                left: 22,
                right: 22,
                bottom: 4,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0.34,
                    child: Image.asset(
                      'assets/illustrations/home/home_store_background.png',
                      fit: BoxFit.contain,
                      alignment: Alignment.bottomCenter,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ),
              CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    sliver: SliverToBoxAdapter(
                      child: _HomeHeader(
                        user: user,
                        selectedStore: selectedStore,
                        hasMultipleStores: hasMultipleStores,
                        onSwitchStore: onSwitchStore,
                        onSignOut: onSignOut,
                        onOpenPrivacyPolicy: onOpenPrivacyPolicy,
                        onDeleteAccount: onDeleteAccount,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    sliver: SliverToBoxAdapter(
                      child: workspaces.isEmpty
                          ? const _NoWorkspaceState()
                          : _WorkspaceLayout(workspaces: workspaces),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.user,
    required this.selectedStore,
    required this.hasMultipleStores,
    required this.onSwitchStore,
    required this.onSignOut,
    required this.onOpenPrivacyPolicy,
    required this.onDeleteAccount,
  });

  final UserProfile user;
  final StoreMembershipSummary selectedStore;
  final bool hasMultipleStores;
  final VoidCallback onSwitchStore;
  final VoidCallback onSignOut;
  final VoidCallback onOpenPrivacyPolicy;
  final VoidCallback onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = user.displayName.trim().isEmpty
        ? '?'
        : user.displayName.trim().characters.first.toUpperCase();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                selectedStore.storeName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 7),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.actionContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    selectedStore.roleBadgeLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.action,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        PopupMenuButton<_AccountAction>(
          key: homeProfileMenuKey,
          tooltip: 'Account menu',
          onSelected: (action) {
            switch (action) {
              case _AccountAction.identity:
                break;
              case _AccountAction.switchStore:
                onSwitchStore();
              case _AccountAction.privacyPolicy:
                onOpenPrivacyPolicy();
              case _AccountAction.deleteAccount:
                onDeleteAccount();
              case _AccountAction.signOut:
                onSignOut();
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: _AccountAction.identity,
              enabled: false,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 220),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.phoneNumber,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const PopupMenuDivider(),
            if (hasMultipleStores)
              const PopupMenuItem(
                value: _AccountAction.switchStore,
                child: _AccountMenuRow(
                  icon: Icons.storefront_outlined,
                  label: 'Switch store',
                ),
              ),
            const PopupMenuItem(
              value: _AccountAction.privacyPolicy,
              child: _AccountMenuRow(
                icon: Icons.privacy_tip_outlined,
                label: 'Privacy policy',
              ),
            ),
            const PopupMenuItem(
              value: _AccountAction.signOut,
              child: _AccountMenuRow(
                icon: Icons.logout_rounded,
                label: 'Sign out',
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: _AccountAction.deleteAccount,
              child: _AccountMenuRow(
                icon: Icons.delete_outline_rounded,
                label: 'Delete account',
                destructive: true,
              ),
            ),
          ],
          child: Semantics(
            button: true,
            label: 'Open account menu',
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.ink,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1F20242A),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Text(
                    initial,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Positioned(
                    right: 3,
                    bottom: 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(1),
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 15,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _WorkspaceLayout extends StatelessWidget {
  const _WorkspaceLayout({required this.workspaces});

  final List<_WorkspaceDefinition> workspaces;

  @override
  Widget build(BuildContext context) {
    final hero = workspaces.where((workspace) => workspace.isHero).firstOrNull;
    final secondary = workspaces
        .where((workspace) => !workspace.isHero)
        .toList();
    final textScale = MediaQuery.textScalerOf(context).scale(1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final useColumns = constraints.maxWidth >= 330 && textScale <= 1.4;
        final children = <Widget>[
          if (hero != null) _HomeWorkspaceCard(definition: hero, height: 224),
        ];

        // Secondary cards pair up two per row on wide, single-scale screens;
        // otherwise they stack. Rows of at most two keep three or more cards
        // readable instead of squeezing them into one cramped line.
        for (var start = 0; start < secondary.length; start += 2) {
          final end = (start + 2 <= secondary.length)
              ? start + 2
              : secondary.length;
          final row = secondary.sublist(start, end);
          if (children.isNotEmpty) children.add(const SizedBox(height: 16));
          if (useColumns && row.length == 2) {
            children.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var index = 0; index < row.length; index++) ...[
                    if (index > 0) const SizedBox(width: 16),
                    Expanded(
                      child: _HomeWorkspaceCard(
                        definition: row[index],
                        height: 252,
                      ),
                    ),
                  ],
                ],
              ),
            );
          } else {
            final stackHeight = hero == null && secondary.length == 1
                ? 260.0
                : 220.0;
            for (var index = 0; index < row.length; index++) {
              if (index > 0) children.add(const SizedBox(height: 16));
              children.add(
                _HomeWorkspaceCard(definition: row[index], height: stackHeight),
              );
            }
          }
        }

        return Column(children: children);
      },
    );
  }
}

class _HomeWorkspaceCard extends StatelessWidget {
  const _HomeWorkspaceCard({required this.definition, required this.height});

  final _WorkspaceDefinition definition;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '${definition.title}. ${definition.description}',
      child: SizedBox(
        key: definition.key,
        width: double.infinity,
        height: height,
        child: Material(
          color: definition.color,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: definition.onTap,
            child: Stack(
              children: [
                Positioned(
                  right: definition.isHero ? -10 : -22,
                  bottom: definition.isHero ? -28 : -20,
                  width: definition.isHero ? 245 : 190,
                  height: definition.isHero ? 185 : 180,
                  child: Image.asset(
                    definition.asset,
                    fit: BoxFit.contain,
                    alignment: Alignment.bottomRight,
                    excludeFromSemantics: true,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(22),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: definition.isHero ? 180 : 150,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          definition.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Flexible(
                          child: Text(
                            definition.description,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.mutedInk,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const Spacer(),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0xD9FFFFFF),
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox(
                            width: 38,
                            height: 38,
                            child: Icon(
                              Icons.arrow_forward_rounded,
                              size: 20,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoWorkspaceState extends StatelessWidget {
  const _NoWorkspaceState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 80, horizontal: 24),
      child: Column(
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 48,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 18),
          Text(
            'No workspaces available',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Ask the store owner to update your access.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _AccountMenuRow extends StatelessWidget {
  const _AccountMenuRow({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.error : null;
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}

class _WorkspaceDefinition {
  const _WorkspaceDefinition({
    required this.key,
    required this.title,
    required this.description,
    required this.asset,
    required this.color,
    required this.onTap,
    this.isHero = false,
  });

  final Key key;
  final String title;
  final String description;
  final String asset;
  final Color color;
  final VoidCallback onTap;
  final bool isHero;
}

enum _AccountAction {
  identity,
  switchStore,
  privacyPolicy,
  signOut,
  deleteAccount,
}
