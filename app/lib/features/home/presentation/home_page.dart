import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/theme/app_colors.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/orders/application/waiting_orders_count.dart';

const homeBillingCardKey = ValueKey('home-billing-card');
const homeOrdersCardKey = ValueKey('home-orders-card');
const homeBillsCardKey = ValueKey('home-bills-card');
const homeCustomersCardKey = ValueKey('home-customers-card');
const homeInventoryCardKey = ValueKey('home-inventory-card');
const homeStaffCardKey = ValueKey('home-staff-card');
const homeProfileButtonKey = ValueKey('home-profile-button');
const homeOrdersBadgeKey = ValueKey('home-orders-badge');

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
    this.ordersWaiting,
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

  /// Live count for the Orders card; null while unknown or not permitted.
  final WaitingOrdersCount? ordersWaiting;

  @override
  Widget build(BuildContext context) {
    final ordersBadge = _ordersBadgeText(context, ordersWaiting);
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
          asset: 'assets/illustrations/home/home_orders_green.png',
          color: AppColors.ordersContainer,
          onTap: onOpenOrders,
          badges: ordersBadge,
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
          child: Material(
            color: AppColors.ink,
            shape: const CircleBorder(),
            elevation: 3,
            shadowColor: AppColors.ink,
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
          if (hero != null)
            _HomeWorkspaceCard(
              definition: hero,
              height: 224,
              width: constraints.maxWidth,
            ),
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
              // Equal heights: a card that grows (large text, a live badge)
              // pulls its partner with it.
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < row.length; index++) ...[
                      if (index > 0) const SizedBox(width: 16),
                      Expanded(
                        child: _HomeWorkspaceCard(
                          definition: row[index],
                          height: 236,
                          width: (constraints.maxWidth - 16) / 2,
                          paired: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          } else {
            final stackHeight = hero == null && secondary.length == 1
                ? 260.0
                : 220.0;
            for (var index = 0; index < row.length; index++) {
              if (index > 0) children.add(const SizedBox(height: 16));
              children.add(
                _HomeWorkspaceCard(
                  definition: row[index],
                  height: stackHeight,
                  width: constraints.maxWidth,
                ),
              );
            }
          }
        }

        return Column(children: children);
      },
    );
  }
}

/// A workspace card. [height] is a minimum: the card grows with its text, so
/// large system font sizes never clip the title or description.
class _HomeWorkspaceCard extends StatelessWidget {
  const _HomeWorkspaceCard({
    required this.definition,
    required this.height,
    required this.width,
    this.paired = false,
  });

  final _WorkspaceDefinition definition;
  final double height;

  /// The card's width, from the layout. Passed in rather than measured so
  /// the card supports intrinsic height (pairs size to the taller card).
  final double width;

  /// Half-width card in a two-up row.
  final bool paired;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final label = [
      l10n.homeCardSemanticLabel(definition.description, definition.title),
      for (final badge in definition.badges) badge.text,
    ].join('. ');

    // One announcement per card: the label carries title, description and
    // any live count, so the texts inside are excluded.
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: definition.onTap,
      child: SizedBox(
        key: definition.key,
        width: double.infinity,
        child: Material(
          color: definition.color,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: definition.onTap,
            child: Builder(
              builder: (context) {
                // Half cards keep their art to the right of the arrow; wide
                // cards keep it beside the text.
                final maxImageWidth = definition.isHero ? 245.0 : 190.0;
                final share = definition.isHero
                    ? 0.76
                    : paired
                    ? 0.68
                    : 0.5;
                final imageWidth = (width * share)
                    .clamp(0, maxImageWidth)
                    .toDouble();
                final imageHeight =
                    imageWidth * (definition.isHero ? 185 / 245 : 180 / 190);
                final cacheWidth =
                    (imageWidth * MediaQuery.devicePixelRatioOf(context))
                        .ceil();
                final textWidth = paired ? width - 44 : width * 0.56;
                final endInset = (width - 22 - textWidth).clamp(22.0, width);

                return ConstrainedBox(
                  constraints: BoxConstraints(minHeight: height),
                  child: IntrinsicHeight(
                    child: Stack(
                      children: [
                        PositionedDirectional(
                          end: definition.isHero ? -10 : -8,
                          bottom: definition.isHero ? -28 : -12,
                          width: imageWidth,
                          height: imageHeight,
                          child: Image.asset(
                            definition.asset,
                            cacheWidth: cacheWidth,
                            fit: BoxFit.contain,
                            alignment: AlignmentDirectional.bottomEnd,
                            excludeFromSemantics: true,
                          ),
                        ),
                        // The end inset, not a max-width box, narrows the text:
                        // intrinsic height measures through padding but not
                        // through a ConstrainedBox, and the card sizes by it.
                        Padding(
                          padding: EdgeInsetsDirectional.fromSTEB(
                            22,
                            22,
                            endInset,
                            22,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                definition.title,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                definition.description,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AppColors.mutedInk,
                                  fontWeight: FontWeight.w600,
                                  height: 1.25,
                                ),
                              ),
                              if (definition.badges.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                _CardBadges(badges: definition.badges),
                              ],
                              const Spacer(),
                              const SizedBox(height: 16),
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
                      ],
                    ),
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

/// The Orders card's live lines: "2 new" when orders wait for a decision,
/// then the total still being worked on. Empty when nothing is waiting.
List<_CardBadge> _ordersBadgeText(
  BuildContext context,
  WaitingOrdersCount? waiting,
) {
  if (waiting == null || waiting.count == 0) return const [];
  final l10n = context.l10n;
  return [
    if (waiting.newCount > 0)
      _CardBadge(l10n.ordersNewCount(waiting.newCount), urgent: true),
    // "10 new · 10 waiting" says one thing twice: skip the total when every
    // waiting order is new.
    if (waiting.more || waiting.newCount < waiting.count)
      _CardBadge(
        waiting.more
            ? l10n.ordersWaitingMany(waiting.count)
            : l10n.ordersWaitingCount(waiting.count),
      ),
  ];
}

class _CardBadge {
  const _CardBadge(this.text, {this.urgent = false});

  final String text;
  final bool urgent;
}

class _CardBadges extends StatelessWidget {
  const _CardBadges({required this.badges});

  final List<_CardBadge> badges;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    return Wrap(
      key: homeOrdersBadgeKey,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final badge in badges)
          DecoratedBox(
            decoration: BoxDecoration(
              color: badge.urgent ? AppColors.warning : AppColors.surface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 10, 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (badge.urgent) ...[
                    const Icon(
                      Icons.notifications_active,
                      size: 15,
                      color: AppColors.surface,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      badge.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style?.copyWith(
                        color: badge.urgent ? AppColors.surface : AppColors.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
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
    this.badges = const [],
  });

  final Key key;
  final String title;
  final String description;
  final String asset;
  final Color color;
  final VoidCallback onTap;
  final bool isHero;
  final List<_CardBadge> badges;
}
