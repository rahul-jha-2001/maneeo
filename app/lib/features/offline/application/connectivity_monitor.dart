import 'package:connectivity_plus/connectivity_plus.dart';

/// A replaceable source of online/offline scheduling hints.
///
/// A hint only reports whether a network transport appears available. It is
/// never evidence that any API write succeeded, so callers must never mark an
/// outbox operation acknowledged because of a hint — only a server
/// acknowledgement may do that.
abstract interface class ConnectivityMonitor {
  /// Emits `true` while at least one network transport is available.
  ///
  /// Consecutive equal values are suppressed so callers only see edges.
  Stream<bool> get onlineHints;

  /// The current availability, as a one-shot read.
  Future<bool> get currentHint;
}

/// The production [ConnectivityMonitor], backed by `connectivity_plus`.
///
/// All plugin result types are confined to this adapter; the rest of the app
/// only sees a normalized boolean hint. Both the change stream and the one-shot
/// check are injectable so the adapter can be exercised without platform
/// channels.
class ConnectivityPlusMonitor implements ConnectivityMonitor {
  ConnectivityPlusMonitor({
    Stream<List<ConnectivityResult>>? changes,
    Future<List<ConnectivityResult>> Function()? check,
  }) : _changes = changes ?? Connectivity().onConnectivityChanged,
       _check = check ?? Connectivity().checkConnectivity;

  final Stream<List<ConnectivityResult>> _changes;
  final Future<List<ConnectivityResult>> Function() _check;

  @override
  Stream<bool> get onlineHints => _changes.map(isOnline).distinct();

  @override
  Future<bool> get currentHint async => isOnline(await _check());

  /// A result set is online when it contains any transport other than `none`.
  static bool isOnline(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);
}
