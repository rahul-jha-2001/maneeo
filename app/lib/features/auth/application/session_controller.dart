import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maneeo/core/errors/app_exception.dart';
import 'package:maneeo/core/network/api_client.dart';
import 'package:maneeo/core/providers/repository_providers.dart';
import 'package:maneeo/features/auth/data/auth_gateway.dart';
import 'package:maneeo/features/auth/domain/auth_models.dart';
import 'package:maneeo/features/auth/domain/join_code.dart';
import 'package:maneeo/features/auth/domain/store_type.dart';
// The session owns when the device cache must be cleared: on a store change
// before the new store is downloaded, and on sign-out before the signed-out UI
// is exposed.
import 'package:maneeo/features/offline/domain/offline_models.dart';
import 'package:maneeo/features/push/push_providers.dart';
import 'package:maneeo/features/sync/application/sync_providers.dart';
import 'package:uuid/uuid.dart';

sealed class SessionState {
  const SessionState();
}

class SessionInitializing extends SessionState {
  const SessionInitializing();
}

class SessionSignedOut extends SessionState {
  const SessionSignedOut();
}

class SessionNeedsProfile extends SessionState {
  const SessionNeedsProfile({
    required this.phoneNumber,
    this.isSubmitting = false,
    this.error,
  });

  final String? phoneNumber;
  final bool isSubmitting;
  final AppException? error;

  SessionNeedsProfile copyWith({bool? isSubmitting, AppException? error}) {
    return SessionNeedsProfile(
      phoneNumber: phoneNumber,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: error,
    );
  }
}

class SessionNeedsStoreAction extends SessionState {
  const SessionNeedsStoreAction({
    required this.user,
    this.isSubmitting = false,
    this.error,
  });

  final UserProfile user;
  final bool isSubmitting;
  final AppException? error;

  SessionNeedsStoreAction copyWith({bool? isSubmitting, AppException? error}) {
    return SessionNeedsStoreAction(
      user: user,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: error,
    );
  }
}

class SessionPendingApproval extends SessionState {
  const SessionPendingApproval({
    required this.user,
    required this.pendingRequests,
    this.isRefreshing = false,
    this.error,
  });

  final UserProfile user;
  final List<PendingAccessRequestSummary> pendingRequests;
  final bool isRefreshing;
  final AppException? error;

  SessionPendingApproval copyWith({
    bool? isRefreshing,
    AppException? error,
    List<PendingAccessRequestSummary>? pendingRequests,
  }) {
    return SessionPendingApproval(
      user: user,
      pendingRequests: pendingRequests ?? this.pendingRequests,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      error: error,
    );
  }
}

class SessionNeedsStoreSelection extends SessionState {
  const SessionNeedsStoreSelection({required this.user, required this.stores});

  final UserProfile user;
  final List<StoreMembershipSummary> stores;
}

class SessionReady extends SessionState {
  const SessionReady({
    required this.user,
    required this.selectedStore,
    required this.allStores,
    this.offlineAccess = OfflineAccess.writable,
  });

  final UserProfile user;
  final StoreMembershipSummary selectedStore;
  final List<StoreMembershipSummary> allStores;

  /// Whether the cached authorization still permits local writes.
  ///
  /// A live bootstrap is always [OfflineAccess.writable]; a session restored
  /// from cache after a network failure may be [OfflineAccess.readOnlyExpired]
  /// so the UI can keep the store readable while refusing edits.
  final OfflineAccess offlineAccess;
}

class SessionError extends SessionState {
  const SessionError({required this.error});

  final AppException error;
}

class SessionController extends Notifier<SessionState> {
  AuthGateway get _authGateway => ref.read(authGatewayProvider);
  ApiClient get _apiClient => ref.read(apiClientProvider);
  final Uuid _uuid = const Uuid();
  StreamSubscription<String?>? _authSubscription;
  String? _selectedStoreId;
  String? _lastBootstrappedUid;
  var _isBootstrapping = false;
  String? _retainedCreateStoreIdentity;
  String? _retainedCreateStoreKey;

  /// The server-provided authorization window from the most recent successful
  /// bootstrap. Cached verbatim; never extended locally.
  DateTime? _lastValidatedAt;
  DateTime? _lastOfflineValidUntil;

  /// Monotonic epoch of the current authentication/store context.
  ///
  /// Advanced on every store change, sign-out, and new sign-in so in-flight
  /// sync work can detect that its completion belongs to an older context and
  /// must not be written into the new cache.
  int _sessionEpoch = 0;

  String? get currentStoreId => _selectedStoreId;

  int get sessionEpoch => _sessionEpoch;

  void _advanceSessionEpoch() => _sessionEpoch++;

  void _applySelectedStore(String? storeId) {
    final changed = storeId != _selectedStoreId;
    _selectedStoreId = storeId;
    ref.read(selectedStoreIdProvider.notifier).setStoreId(storeId);
    if (changed) _advanceSessionEpoch();
  }

  /// Clears the device cache for a store transition.
  ///
  /// A cache failure is rethrown so the caller can decide whether to proceed:
  /// [selectStore] aborts the switch on failure, while sign-out logs the error
  /// but still completes (the cache's store stamp prevents a stale store from
  /// being read afterwards). This prevents silently exposing the previous
  /// store's cached products after a failed clear.
  Future<void> _clearStoreCache(String? nextStoreId) async {
    final sessionStore = ref.read(offlineSessionStoreProvider);
    if (nextStoreId == null) {
      await sessionStore.clearForSignOut();
    } else if (await sessionStore.cachedStoreId() != nextStoreId) {
      // Choosing the store the device already holds (every restart of a
      // multi-store account) keeps its catalogue and its unsynced bill work.
      await sessionStore.clearForStoreChange(nextStoreId);
    }
  }

  /// The store whose data this device holds, when it is one of [stores].
  ///
  /// Sign-out erases the cache, so a stamped store always belongs to the
  /// signed-in user. A read failure means no remembered store.
  Future<String?> _rememberedStoreId(
    List<StoreMembershipSummary> stores,
  ) async {
    try {
      final cached = await ref
          .read(offlineSessionStoreProvider)
          .cachedStoreId();
      if (cached == null) return null;
      return stores.any((s) => s.storeId == cached) ? cached : null;
    } catch (_) {
      return null;
    }
  }

  /// Persists the selected store's bootstrap authorization when the backend
  /// supplied its validity window.
  ///
  /// A cache-write failure never fails an otherwise successful bootstrap: the
  /// user stays signed in and offline access simply remains unavailable until
  /// the next successful bootstrap.
  Future<void> _cacheAuthorization(
    UserProfile user,
    StoreMembershipSummary membership,
  ) async {
    final validatedAt = _lastValidatedAt;
    final validUntil = _lastOfflineValidUntil;
    if (validatedAt == null || validUntil == null) return;
    try {
      await ref
          .read(offlineSessionStoreProvider)
          .cache(
            OfflineAuthorization(
              user: user,
              membership: membership,
              validatedAt: validatedAt,
              validUntil: validUntil,
            ),
          );
    } catch (_) {
      // Offline access stays unavailable until the next bootstrap.
    }
  }

  /// Restores a cached [SessionReady] when a bootstrap fails offline.
  ///
  /// Returns `false` unless the cache belongs to the same Firebase UID (and,
  /// when a store is already selected, the same store) and is still active. A
  /// first sign-in on a fresh device therefore never succeeds offline.
  Future<bool> _restoreCachedSession({bool requireWritable = false}) async {
    final uid = _authGateway.currentUid;
    if (uid == null) return false;
    try {
      final sessionStore = ref.read(offlineSessionStoreProvider);
      final cached = await sessionStore.read();
      if (cached == null || cached.firebaseUid != uid) return false;
      if (_selectedStoreId != null && _selectedStoreId != cached.storeId) {
        return false;
      }
      final access = await sessionStore.evaluate(
        firebaseUid: uid,
        storeId: cached.storeId,
        now: ref.read(syncNowProvider)(),
      );
      if (access == OfflineAccess.unavailable) return false;
      if (requireWritable && access != OfflineAccess.writable) return false;
      _applySelectedStore(cached.storeId);
      state = SessionReady(
        user: cached.user,
        selectedStore: cached.membership,
        allStores: [cached.membership],
        offlineAccess: access,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  SessionState build() {
    ref.onDispose(() {
      _authSubscription?.cancel();
    });

    try {
      _authSubscription = _authGateway.authStateChanges.listen((uid) async {
        if (uid == null) {
          _lastBootstrappedUid = null;
          _applySelectedStore(null);
          try {
            await _clearStoreCache(null);
          } catch (_) {
            // Cache clearing failed; proceed with sign-out anyway. The cache's
            // store stamp prevents stale data from being read for a new store.
          }
          state = const SessionSignedOut();
        } else {
          if (_lastBootstrappedUid == uid) {
            return;
          }
          _lastBootstrappedUid = uid;
          bootstrap();
        }
      });

      final initialUid = _authGateway.currentUid;
      if (initialUid != null) {
        _lastBootstrappedUid = initialUid;
        Future.microtask(_openThenBootstrap);
        return const SessionInitializing();
      } else {
        return const SessionSignedOut();
      }
    } catch (_) {
      // In test environments where Firebase is not initialized
      return const SessionSignedOut();
    }
  }

  /// Opens at once from a still-writable cached session, then confirms it with
  /// the server in the background. Without one, the app waits for bootstrap.
  ///
  /// The cached session only covers what the device already holds; the server
  /// still authorizes every request, and a denial from the bootstrap replaces
  /// the session as usual.
  Future<void> _openThenBootstrap() async {
    await _restoreCachedSession(requireWritable: true);
    await bootstrap();
  }

  Future<void> bootstrap() async {
    if (_isBootstrapping) return;
    _isBootstrapping = true;
    try {
      final key = _uuid.v4();
      final responseData = await _apiClient.post(
        '/api/v1/auth/bootstrap',
        body: <String, dynamic>{},
        idempotencyKey: key,
        includeStoreContext: false,
      );

      final bootstrap = BootstrapResponse.fromJson(
        responseData as Map<String, dynamic>,
      );
      await _handleBootstrapSuccess(bootstrap);
    } on DisplayNameRequiredException {
      state = SessionNeedsProfile(phoneNumber: _authGateway.currentPhoneNumber);
    } on AppException catch (e) {
      // Only an unreachable or unavailable server may fall back to the cached
      // session; a server denial (forbidden, permission, validation) must never
      // grant offline access.
      // A server fault (5xx) is not a denial either.
      final unreachable =
          e is NetworkUnavailableException ||
          e is ServerUnavailableException ||
          e is UnexpectedServerException;
      if (unreachable && await _restoreCachedSession()) {
        return;
      }
      state = SessionError(error: e);
    } catch (e) {
      // Not a server answer at all (a platform or token failure): keep a
      // usable cached session rather than replacing an open app with an
      // error screen.
      if (await _restoreCachedSession()) return;
      state = SessionError(error: UnexpectedServerException(e.toString()));
    } finally {
      _isBootstrapping = false;
    }
  }

  Future<void> submitProfile(String displayName) async {
    final current = state;
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      if (current is SessionNeedsProfile) {
        state = current.copyWith(
          error: const ValidationException('Name cannot be empty.'),
        );
      }
      return;
    }

    if (current is SessionNeedsProfile) {
      state = current.copyWith(isSubmitting: true, error: null);
    }

    try {
      final key = _uuid.v4();
      final responseData = await _apiClient.post(
        '/api/v1/auth/bootstrap',
        body: {'display_name': trimmed},
        idempotencyKey: key,
        includeStoreContext: false,
      );

      final bootstrap = BootstrapResponse.fromJson(
        responseData as Map<String, dynamic>,
      );
      await _handleBootstrapSuccess(bootstrap);
    } on AppException catch (e) {
      if (state is SessionNeedsProfile) {
        state = (state as SessionNeedsProfile).copyWith(
          isSubmitting: false,
          error: e,
        );
      } else {
        state = SessionError(error: e);
      }
    } catch (e) {
      final err = UnexpectedServerException(e.toString());
      if (state is SessionNeedsProfile) {
        state = (state as SessionNeedsProfile).copyWith(
          isSubmitting: false,
          error: err,
        );
      } else {
        state = SessionError(error: err);
      }
    }
  }

  Future<void> createStore(String storeName, StoreType storeType) async {
    final current = state;
    final trimmed = storeName.trim();
    if (trimmed.isEmpty) {
      if (current is SessionNeedsStoreAction) {
        state = current.copyWith(
          error: const ValidationException('Store name cannot be empty.'),
        );
      }
      return;
    }

    if (current is SessionNeedsStoreAction) {
      state = current.copyWith(isSubmitting: true, error: null);
    }

    final requestIdentity = '$trimmed\u0000${storeType.apiValue}';
    if (_retainedCreateStoreIdentity != requestIdentity) {
      _retainedCreateStoreIdentity = requestIdentity;
      _retainedCreateStoreKey = _uuid.v4();
    }
    final key = _retainedCreateStoreKey!;

    try {
      await _apiClient.post(
        '/api/v1/stores',
        body: {'name': trimmed, 'store_type': storeType.apiValue},
        idempotencyKey: key,
        includeStoreContext: false,
      );

      _clearRetainedCreateStoreRequest();
      await bootstrap();
    } on NetworkUnavailableException catch (e) {
      if (state is SessionNeedsStoreAction) {
        state = (state as SessionNeedsStoreAction).copyWith(
          isSubmitting: false,
          error: e,
        );
      } else {
        state = SessionError(error: e);
      }
    } on AppException catch (e) {
      _clearRetainedCreateStoreRequest();
      if (state is SessionNeedsStoreAction) {
        state = (state as SessionNeedsStoreAction).copyWith(
          isSubmitting: false,
          error: e,
        );
      } else {
        state = SessionError(error: e);
      }
    } catch (e) {
      _clearRetainedCreateStoreRequest();
      final err = UnexpectedServerException(e.toString());
      if (state is SessionNeedsStoreAction) {
        state = (state as SessionNeedsStoreAction).copyWith(
          isSubmitting: false,
          error: err,
        );
      } else {
        state = SessionError(error: err);
      }
    }
  }

  void _clearRetainedCreateStoreRequest() {
    _retainedCreateStoreIdentity = null;
    _retainedCreateStoreKey = null;
  }

  Future<void> submitAccessRequest(String joinCode) async {
    final current = state;
    final trimmed = joinCode.trim();
    if (!isValidJoinCode(trimmed)) {
      if (current is SessionNeedsStoreAction) {
        state = current.copyWith(
          error: const ValidationException(
            'Invalid 6-character store join code.',
          ),
        );
      }
      return;
    }

    final normalized = normalizeJoinCode(trimmed);
    if (current is SessionNeedsStoreAction) {
      state = current.copyWith(isSubmitting: true, error: null);
    }

    try {
      final key = _uuid.v4();
      await _apiClient.post(
        '/api/v1/store-access-requests',
        body: {'join_code': normalized},
        idempotencyKey: key,
        includeStoreContext: false,
      );

      await bootstrap();
    } on AppException catch (e) {
      if (state is SessionNeedsStoreAction) {
        state = (state as SessionNeedsStoreAction).copyWith(
          isSubmitting: false,
          error: e,
        );
      } else {
        state = SessionError(error: e);
      }
    } catch (e) {
      final err = UnexpectedServerException(e.toString());
      if (state is SessionNeedsStoreAction) {
        state = (state as SessionNeedsStoreAction).copyWith(
          isSubmitting: false,
          error: err,
        );
      } else {
        state = SessionError(error: err);
      }
    }
  }

  Future<void> refreshPendingRequests() async {
    final current = state;
    if (current is SessionPendingApproval) {
      state = current.copyWith(isRefreshing: true, error: null);
    }
    await bootstrap();
  }

  Future<void> _handleBootstrapSuccess(BootstrapResponse bootstrap) async {
    _lastValidatedAt = bootstrap.validatedAt;
    _lastOfflineValidUntil = bootstrap.offlineValidUntil;

    if (bootstrap.stores.isEmpty) {
      final hasPending = bootstrap.pendingAccessRequests.any(
        (r) => r.status == 'pending',
      );
      if (hasPending) {
        state = SessionPendingApproval(
          user: bootstrap.user,
          pendingRequests: bootstrap.pendingAccessRequests,
        );
      } else {
        state = SessionNeedsStoreAction(user: bootstrap.user);
      }
      return;
    }

    if (bootstrap.stores.length == 1) {
      _applySelectedStore(bootstrap.stores.first.storeId);
      state = SessionReady(
        user: bootstrap.user,
        selectedStore: bootstrap.stores.first,
        allStores: bootstrap.stores,
      );
      await _cacheAuthorization(bootstrap.user, bootstrap.stores.first);
      return;
    }

    final rememberedId =
        _selectedStoreId ?? await _rememberedStoreId(bootstrap.stores);
    if (rememberedId != null) {
      final existing = bootstrap.stores
          .where((s) => s.storeId == rememberedId)
          .firstOrNull;
      if (existing != null) {
        _applySelectedStore(rememberedId);
        state = SessionReady(
          user: bootstrap.user,
          selectedStore: existing,
          allStores: bootstrap.stores,
        );
        await _cacheAuthorization(bootstrap.user, existing);
        return;
      }
    }

    state = SessionNeedsStoreSelection(
      user: bootstrap.user,
      stores: bootstrap.stores,
    );
  }

  Future<void> selectStore(String storeId) async {
    final current = state;
    if (current is SessionNeedsStoreSelection) {
      final selected = current.stores.firstWhere(
        (s) => s.storeId == storeId,
        orElse: () => throw const StoreAccessDeniedException(),
      );
      // Clear the previous store's cache before the new store is downloaded.
      await _clearStoreCache(selected.storeId);
      _applySelectedStore(selected.storeId);
      state = SessionReady(
        user: current.user,
        selectedStore: selected,
        allStores: current.stores,
      );
      await _cacheAuthorization(current.user, selected);
    } else if (current is SessionReady) {
      final selected = current.allStores.firstWhere(
        (s) => s.storeId == storeId,
        orElse: () => throw const StoreAccessDeniedException(),
      );
      await _clearStoreCache(selected.storeId);
      _applySelectedStore(selected.storeId);
      state = SessionReady(
        user: current.user,
        selectedStore: selected,
        allStores: current.allStores,
        offlineAccess: current.offlineAccess,
      );
      await _cacheAuthorization(current.user, selected);
    }
  }

  Future<void>? _signOutInFlight;

  /// Signs out. Re-entrant: a call while one is running (for example from the
  /// API client's session-expired callback when the push-token DELETE answers
  /// 401) returns the same future instead of starting another.
  Future<void> signOut() => _signOutInFlight ??= _signOut().whenComplete(
    () => _signOutInFlight = null,
  );

  Future<void> _signOut() async {
    // Stop pushes for this device while the token can still authorize the
    // request. Bounded so an offline or hung request never delays sign-out;
    // the registrar swallows and logs any failure.
    try {
      await ref
          .read(pushTokenRegistrarProvider)
          .unregister()
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
    _applySelectedStore(null);
    // Clear every store-owned table and the sync metadata before the
    // signed-out UI is exposed. A cache failure is logged but does not block
    // sign-out: the cache's store stamp prevents a stale store from being
    // read afterwards.
    try {
      await _clearStoreCache(null);
    } catch (_) {
      // Logged; proceed with sign-out.
    }
    await _authGateway.signOut();
    state = const SessionSignedOut();
  }

  /// Deletes the signed-in account and its personal data on the server.
  ///
  /// Rethrows the server's refusal so the caller can explain it: the request
  /// fails when the user is the only owner of a shop that still has other
  /// staff. Only a confirmed deletion signs the user out.
  Future<void> deleteAccount() async {
    await _apiClient.delete(
      '/api/v1/auth/me',
      idempotencyKey: _uuid.v4(),
      includeStoreContext: false,
    );
    await signOut();
  }
}
