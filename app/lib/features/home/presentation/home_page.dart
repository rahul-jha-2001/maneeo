import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';

const homeBillingCardKey = ValueKey('home-billing-card');
const homeOrdersCardKey = ValueKey('home-orders-card');
const homeBillsCardKey = ValueKey('home-bills-card');
const homeCustomersCardKey = ValueKey('home-customers-card');
const homeInventoryCardKey = ValueKey('home-inventory-card');
const homeStaffCardKey = ValueKey('home-staff-card');
const homeProfileButtonKey = ValueKey('home-profile-button');

const _homeContentMaxWidth = 720.0;

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.user,
    required this.selectedStore,
    required this.onOpenBilling,
    required this.onOpenOrders,
    required this.onOpenBills,
    required this.onOpenCustomers,
    required this.onOpenInventory,
    required this.onOpenStaff,
    required this.onOpenProfile,
  });

  final UserProfile user;
  final StoreMembershipSummary selectedStore;
  final VoidCallback onOpenBilling;
  final VoidCallback onOpenOrders;
  final VoidCallback onOpenBills;
  final VoidCallback onOpenCustomers;
  final VoidCallback onOpenInventory;
  final VoidCallback onOpenStaff;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final workspaces = <_WorkspaceDefinition>[
      if (selectedStore.can('billing.read'))
        _WorkspaceDefinition(
          key: homeBillingCardKey,
          title: context.l10n.homeBillingTitle,
          description: context.l10n.homeBillingDescription,
          asset: 'assets/illustrations/home/home_billing.png',
          color: AppColors.actionContainer,
          onTap: onOpenBilling,
          isHero: true,
        ),
      if (selectedStore.can('orders.read'))
        _WorkspaceDefinition(
          key: homeOrdersCardKey,
          title: context.l10n.ordersHomeTitle,
          description: context.l10n.ordersHomeDescription,
          asset: 'assets/illustrations/home/home_bills.png',
          color: AppColors.copperContainer,
          onTap: onOpenOrders,
        ),
      if (selectedStore.can('billing.read'))
        _WorkspaceDefinition(
          key: homeBillsCardKey,
          title: context.l10n.homeBillsTitle,
          description: context.l10n.homeBillsDescription,
          asset: 'assets/illustrations/home/home_bills.png',
          color: AppColors.actionContainer,
          onTap: onOpenBills,
        ),
      if (selectedStore.can('billing.read'))
        _WorkspaceDefinition(
          key: homeCustomersCardKey,
          title: context.l10n.homeCustomersTitle,
          description: context.l10n.homeCustomersDescription,
          asset: 'assets/illustrations/home/home_customers.png',
          color: AppColors.copperContainer,
          onTap: onOpenCustomers,
        ),
      if (selectedStore.can('inventory.read'))
        _WorkspaceDefinition(
          key: homeInventoryCardKey,
          title: context.l10n.homeInventoryTitle,
          description: context.l10n.homeInventoryDescription,
          asset: 'assets/illustrations/home/home_inventory.png',
          color: AppColors.copperContainer,
          onTap: onOpenInventory,
        ),
      if (selectedStore.can('store.users.manage'))
        _WorkspaceDefinition(
          key: homeStaffCardKey,
          title: context.l10n.homeStaffTitle,
          description: context.l10n.homeStaffDescription,
          asset: 'assets/illustrations/home/home_staff.png',
          color: AppColors.actionContainer,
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
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                sliver: SliverToBoxAdapter(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _homeContentMaxWidth,
                      ),
                      child: _HomeHeader(
                        user: user,
                        selectedStore: selectedStore,
                        onOpenProfile: onOpenProfile,
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                sliver: SliverToBoxAdapter(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _homeContentMaxWidth,
                      ),
                      child: workspaces.isEmpty
                          ? const _NoWorkspaceState()
                          : _WorkspaceLayout(workspaces: workspaces),
                    ),
                  ),
                ),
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
    required this.onOpenProfile,
  });

  final UserProfile user;
  final StoreMembershipSummary selectedStore;
  final VoidCallback onOpenProfile;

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
        Semantics(
          button: true,
          label: context.l10n.homeOpenProfile,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x1F242722),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: AppColors.ink,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: homeProfileButtonKey,
                onTap: onOpenProfile,
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: Center(
                    child: Text(
                      initial,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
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
      label: context.l10n.homeCardSemanticLabel(
        definition.description,
        definition.title,
      ),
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
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxImageWidth = definition.isHero ? 245.0 : 190.0;
                final availableShare = definition.isHero ? 0.76 : 0.92;
                final imageWidth = (constraints.maxWidth * availableShare)
                    .clamp(0, maxImageWidth)
                    .toDouble();
                final imageHeight =
                    imageWidth * (definition.isHero ? 185 / 245 : 180 / 190);
                final cacheWidth =
                    (imageWidth * MediaQuery.devicePixelRatioOf(context))
                        .ceil();

                return Stack(
                  children: [
                    Positioned(
                      right: definition.isHero ? -10 : -8,
                      bottom: definition.isHero ? -28 : -12,
                      width: imageWidth,
                      height: imageHeight,
                      child: Image.asset(
                        definition.asset,
                        cacheWidth: cacheWidth,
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
                );
              },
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
            context.l10n.homeNoWorkspaces,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.homeNoWorkspacesHint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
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
