import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Coalescing lifecycle owner for offline draft synchronization triggers.
class OfflineLifecycleCoordinator {
  OfflineLifecycleCoordinator(this.ref);
  final Ref ref;

  Future<void> onLaunch() async {}
  Future<void> onResume() async {}
  Future<void> onBillingEntry() async {}
  Future<void> onConnectivityRestored() async {}
  Future<void> onMutation() async {}
  Future<void> onManualRetry() async {}

  void dispose() {}
}
