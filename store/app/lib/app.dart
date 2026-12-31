import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/errors/error_messages.dart';
import 'package:maneeo/core/l10n/app_languages.dart';
import 'package:maneeo/core/l10n/l10n_context.dart';
import 'package:maneeo/core/l10n/locale_controller.dart';
import 'package:maneeo/core/presentation/workspace_page.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/core/theme/app_theme.dart';
import 'package:maneeo/features/auth/application/session_controller.dart';
import 'package:maneeo/features/auth/presentation/pending_approval_page.dart';
import 'package:maneeo/features/auth/presentation/profile_setup_page.dart';
import 'package:maneeo/features/auth/presentation/store_action_page.dart';
import 'package:maneeo/features/auth/presentation/store_selection_page.dart';
import 'package:maneeo/features/auth/presentation/users_page.dart';
import 'package:maneeo/features/auth/presentation/welcome_page.dart';
import 'package:maneeo/features/billing/presentation/billing_page.dart';
import 'package:maneeo/features/billing/presentation/history/bills_page.dart';
import 'package:maneeo/features/customers/presentation/customers_page.dart';
import 'package:maneeo/features/home/presentation/home_page.dart';
import 'package:maneeo/features/orders/application/order_list_controller.dart';
import 'package:maneeo/features/orders/application/waiting_orders_count.dart';
import 'package:maneeo/features/orders/presentation/order_detail_page.dart';
import 'package:maneeo/features/orders/presentation/orders_page.dart';
import 'package:maneeo/features/push/push_messages.dart';
import 'package:maneeo/features/push/push_providers.dart';
import 'package:maneeo/features/push/push_token_registrar.dart';
import 'package:maneeo/features/inventory/presentation/inventory_page.dart';
import 'package:maneeo/features/legal/presentation/account_deletion_page.dart';
import 'package:maneeo/features/legal/presentation/legal_document_page.dart';
import 'package:maneeo/features/profile/presentation/profile_page.dart';
import 'package:maneeo/features/scanner/application/sign_in_camera_offer.dart';
import 'package:maneeo/features/scanner/presentation/camera_offer_dialog.dart';
import 'package:maneeo/features/stores/presentation/store_detail_page.dart';
import 'package:maneeo/features/sync/application/sync_controller.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';
import 'package:maneeo/l10n/app_localizations.dart';

/// The app's one navigator. Screens are pushed on top of [_AppRoot], which
/// follows the session state; on sign-out those screens would otherwise stay
/// on top of the signed-out root and hide it.
final _rootNavigatorKey = GlobalKey<NavigatorState>();

class ManeeoApp extends ConsumerWidget {
  const ManeeoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Every sign-out (the buttons, an expired session, account deletion) ends
    // in SessionSignedOut, so closing pushed screens and dialogs here covers
    // them all.
    ref.listen<SessionState>(sessionControllerProvider, (previous, next) {
      if (next is SessionSignedOut && previous is! SessionSignedOut) {
        _rootNavigatorKey.currentState?.popUntil((route) => route.isFirst);
      }
    });

    return MaterialApp(
      navigatorKey: _rootNavigatorKey,
      title: 'Maneeo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: ref.watch(localeControllerProvider),
      supportedLocales: availableLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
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
      SessionInitializing() => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(context.l10n.appConnecting),
            ],
          ),
        ),
      ),
      SessionSignedOut() => const SignedOutWelcomeGate(),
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
                Icon(
                  Icons.error_outline,
                  size: 48,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  userMessageFor(context.l10n, error),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () =>
                      ref.read(sessionControllerProvider.notifier).bootstrap(),
                  child: Text(context.l10n.appRetry),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () =>
                      ref.read(sessionControllerProvider.notifier).signOut(),
                  child: Text(context.l10n.appSignOut),
                ),
              ],
            ),
          ),
        ),
      ),
      SessionReady(:final user, :final selectedStore, :final allStores) =>
        _SyncLifecycle(
          child: HomePage(
            user: user,
            selectedStore: selectedStore,
            ordersWaiting: selectedStore.can('orders.read')
                ? ref.watch(waitingOrdersCountProvider).value
                : null,
            onOpenBilling: () => _openWorkspace(
              context,
              title: context.l10n.appBillingTitle,
              workspace: const BillingPage(),
              permission: 'billing.read',
              storeId: selectedStore.storeId,
              immersive: true,
            ),
            onOpenOrders: () async {
              await _openWorkspace(
                context,
                title: context.l10n.ordersTitle,
                workspace: const OrdersPage(),
                permission: 'orders.read',
                storeId: selectedStore.storeId,
              );
              // Actions inside Orders change what is waiting.
              ref.invalidate(waitingOrdersCountProvider);
            },
            onOpenBills: () => _openWorkspace(
              context,
              title: context.l10n.appBillsTitle,
              workspace: const BillsPage(),
              permission: 'billing.read',
              storeId: selectedStore.storeId,
            ),
            onOpenCustomers: () => _openWorkspace(
              context,
              title: context.l10n.appCustomersTitle,
              workspace: const CustomersPage(),
              permission: 'billing.read',
              storeId: selectedStore.storeId,
            ),
            onOpenInventory: () => _openWorkspace(
              context,
              title: context.l10n.appInventoryTitle,
              workspace: const InventoryPage(),
              permission: 'inventory.read',
              storeId: selectedStore.storeId,
            ),
            onOpenStaff: () => _openWorkspace(
              context,
              title: context.l10n.appStaffTitle,
              workspace: const UsersPage(),
              permission: 'store.users.manage',
              storeId: selectedStore.storeId,
            ),
            onOpenProfile: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ProfilePage(
                    user: user,
                    selectedStore: selectedStore,
                    hasMultipleStores: allStores.length > 1,
                    onSwitchStore: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => StoreSelectionPage(stores: allStores),
                        ),
                      );
                    },
                    onOpenStoreDetail: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              StoreDetailPage(selectedStore: selectedStore),
                        ),
                      );
                    },
                    onOpenPrivacyPolicy: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LegalDocumentPage(
                            title: context.l10n.appPrivacyPolicyTitle,
                            assetPath: LegalDocumentPage.privacyPolicyAsset,
                          ),
                        ),
                      );
                    },
                    onSignOut: () =>
                        ref.read(sessionControllerProvider.notifier).signOut(),
                    onDeleteAccount: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AccountDeletionPage(
                            phoneNumber: user.phoneNumber,
                            displayName: user.displayName,
                            onDeleteAccount: () => ref
                                .read(sessionControllerProvider.notifier)
                                .deleteAccount(),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
    };
  }

  Future<void> _openWorkspace(
    BuildContext context, {
    required String title,
    required Widget workspace,
    required String permission,
    required String storeId,
    bool immersive = false,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _WorkspacePermissionGuard(
          permission: permission,
          storeId: storeId,
          child: WorkspacePage(
            title: title,
            immersive: immersive,
            child: workspace,
          ),
        ),
      ),
    );
  }
}

class _WorkspacePermissionGuard extends ConsumerWidget {
  const _WorkspacePermissionGuard({
    required this.permission,
    required this.storeId,
    required this.child,
  });

  final String permission;
  final String storeId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<SessionState>(sessionControllerProvider, (previous, next) {
      final remainsAllowed =
          next is SessionReady &&
          next.selectedStore.storeId == storeId &&
          next.selectedStore.can(permission);
      if (!remainsAllowed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) {
            Navigator.of(context).maybePop();
          }
        });
      }
    });
    return child;
  }
}

/// Schedules manifest-driven sync checks at the authenticated app root.
///
/// Startup runs once when the authenticated shell first appears; a resume
/// check runs only after the app has been backgrounded past the stale interval.
/// There is no continuous polling.
class _SyncLifecycle extends ConsumerStatefulWidget {
  const _SyncLifecycle({required this.child});

  final Widget child;

  @override
  ConsumerState<_SyncLifecycle> createState() => _SyncLifecycleState();
}

class _SyncLifecycleState extends ConsumerState<_SyncLifecycle>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(syncControllerProvider.notifier)
          .checkAndRefresh(reason: SyncReason.startup);
      _startPush();
      unawaited(_offerCamera());
    });
  }

  final List<StreamSubscription<Map<String, dynamic>>> _pushSubscriptions = [];
  PushTokenRegistrar? _registrar;

  /// Completes once the notification prompt is answered, so the camera offer
  /// never stacks on top of it. It does not wait for the token or the network.
  Future<void> _notificationPrompt = Future<void>.value();

  /// Offers the camera once after sign-in to people who can bill, so the
  /// first scan does not stop at a system prompt. A failure here never blocks
  /// the app: the scanner still explains and asks when it opens.
  Future<void> _offerCamera() async {
    await _notificationPrompt;
    if (!mounted) return;
    final session = ref.read(sessionControllerProvider);
    if (session is! SessionReady ||
        !session.selectedStore.can('billing.read')) {
      return;
    }
    try {
      final offer = ref.read(signInCameraOfferProvider);
      if (!await offer.shouldOffer() || !mounted) return;
      if (await showCameraOfferDialog(context)) {
        await offer.accept();
      } else {
        await offer.decline();
      }
    } catch (error) {
      debugPrint('Camera offer failed: $error');
    }
  }

  /// Registers this device for pushes and listens for order messages. A
  /// failure here (no Firebase, no permission) never blocks the app; the
  /// registration is retried at the next start.
  Future<void> _startPush() async {
    try {
      final registrar = ref.read(pushTokenRegistrarProvider);
      _registrar = registrar;
      registrar.listenForRefresh();
      unawaited(registrar.register());
      _notificationPrompt = registrar.permissionAnswered;
      final messages = ref.read(pushMessageSourceProvider);
      _pushSubscriptions
        ..add(messages.onOpened.listen(_openFromPush))
        ..add(messages.onForeground.listen(_showNewOrder));
      final initial = await messages.initialMessage();
      if (initial != null && mounted) _openFromPush(initial);
    } catch (error) {
      debugPrint('Push setup failed: $error');
    }
  }

  void _openFromPush(Map<String, dynamic> data) {
    if (!mounted) return;
    final storeId = connectedStoreFromPush(data);
    if (storeId != null) {
      _openConnectedStore(storeId);
      return;
    }
    final orderId = orderIdFromPush(data);
    if (orderId == null) return;
    _openOrder(orderId);
  }

  /// Shows the store page, where WhatsApp now reads Connected. The owner is
  /// usually coming back from Meta's tabs in Chrome when they tap this push.
  void _openConnectedStore(String storeId) {
    final session = ref.read(sessionControllerProvider);
    if (session is! SessionReady || session.selectedStore.storeId != storeId) {
      return;
    }
    final selectedStore = session.selectedStore;
    Navigator.of(context)
      ..popUntil((route) => route.isFirst)
      ..push(
        MaterialPageRoute<void>(
          builder: (_) => StoreDetailPage(selectedStore: selectedStore),
        ),
      );
  }

  void _openOrder(String orderId) {
    final session = ref.read(sessionControllerProvider);
    if (session is! SessionReady || !session.selectedStore.can('orders.read')) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _WorkspacePermissionGuard(
          permission: 'orders.read',
          storeId: session.selectedStore.storeId,
          child: OrderDetailPage(orderId: orderId),
        ),
      ),
    );
  }

  void _showNewOrder(Map<String, dynamic> data) {
    final orderId = orderIdFromPush(data);
    if (orderId == null || !mounted) return;
    ref.read(orderListControllerProvider.notifier).refresh();
    ref.invalidate(waitingOrdersCountProvider);
    final l10n = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.ordersNewOrderSnack('${data['number'] ?? ''}')),
        action: SnackBarAction(
          label: l10n.ordersNewOrderOpen,
          onPressed: () {
            if (mounted) _openOrder(orderId);
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final subscription in _pushSubscriptions) {
      subscription.cancel();
    }
    _registrar?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ref
        .read(syncControllerProvider.notifier)
        .checkAndRefresh(reason: SyncReason.appResume);
    // Orders may have arrived while the app was in the background.
    final session = ref.read(sessionControllerProvider);
    if (session is SessionReady && session.selectedStore.can('orders.read')) {
      ref.invalidate(waitingOrdersCountProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    // A store switch changes which shop the token belongs to.
    ref.listen<SessionState>(sessionControllerProvider, (previous, next) {
      if (previous is SessionReady &&
          next is SessionReady &&
          previous.selectedStore.storeId != next.selectedStore.storeId) {
        unawaited(ref.read(pushTokenRegistrarProvider).register());
      }
    });
    // Push text is written in the app's language: tell the backend when it changes.
    ref.listen<Locale?>(localeControllerProvider, (previous, next) {
      if (previous != next && _registrar != null) {
        unawaited(ref.read(pushTokenRegistrarProvider).register());
      }
    });
    return widget.child;
  }
}
