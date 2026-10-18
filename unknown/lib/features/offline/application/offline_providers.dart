import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/features/offline/application/connectivity_monitor.dart';

/// The application's connectivity hint source.
///
/// Overridable so tests and alternative platforms can supply a fake. The hint
/// is a scheduling signal only; it never acknowledges outbox operations.
final connectivityMonitorProvider = Provider<ConnectivityMonitor>((ref) {
  return ConnectivityPlusMonitor();
});

/// The latest availability hint, for status surfaces and sync scheduling.
final onlineHintProvider = StreamProvider<bool>((ref) {
  return ref.watch(connectivityMonitorProvider).onlineHints;
});
