import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/data/auth_gateway.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
import 'package:unknown/features/auth/domain/join_code.dart';
import 'package:unknown/features/auth/domain/store_type.dart';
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
  });

  final UserProfile user;
  final StoreMembershipSummary selectedStore;
  final List<StoreMembershipSummary> allStores;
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

  String? get currentStoreId => _selectedStoreId;

  @override
  SessionState build() {
    ref.onDispose(() {
      _authSubscription?.cancel();
    });

    try {
      _authSubscription = _authGateway.authStateChanges.listen((uid) {
        if (uid == null) {
          _lastBootstrappedUid = null;
          _selectedStoreId = null;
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
        Future.microtask(() => bootstrap());
        return const SessionInitializing();
      } else {
        return const SessionSignedOut();
      }
    } catch (_) {
      // In test environments where Firebase is not initialized
      return const SessionSignedOut();
    }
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
      _handleBootstrapSuccess(bootstrap);
    } on DisplayNameRequiredException {
      state = SessionNeedsProfile(phoneNumber: _authGateway.currentPhoneNumber);
    } on AppException catch (e) {
      state = SessionError(error: e);
    } catch (e) {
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
      _handleBootstrapSuccess(bootstrap);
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

  void _handleBootstrapSuccess(BootstrapResponse bootstrap) {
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
      _selectedStoreId = bootstrap.stores.first.storeId;
      ref.read(selectedStoreIdProvider.notifier).setStoreId(_selectedStoreId);
      state = SessionReady(
        user: bootstrap.user,
        selectedStore: bootstrap.stores.first,
        allStores: bootstrap.stores,
      );
      return;
    }

    if (_selectedStoreId != null) {
      final existing = bootstrap.stores
          .where((s) => s.storeId == _selectedStoreId)
          .firstOrNull;
      if (existing != null) {
        ref.read(selectedStoreIdProvider.notifier).setStoreId(_selectedStoreId);
        state = SessionReady(
          user: bootstrap.user,
          selectedStore: existing,
          allStores: bootstrap.stores,
        );
        return;
      }
    }

    state = SessionNeedsStoreSelection(
      user: bootstrap.user,
      stores: bootstrap.stores,
    );
  }

  void selectStore(String storeId) {
    final current = state;
    if (current is SessionNeedsStoreSelection) {
      final selected = current.stores.firstWhere(
        (s) => s.storeId == storeId,
        orElse: () => throw const StoreAccessDeniedException(),
      );
      _selectedStoreId = selected.storeId;
      ref.read(selectedStoreIdProvider.notifier).setStoreId(_selectedStoreId);
      state = SessionReady(
        user: current.user,
        selectedStore: selected,
        allStores: current.stores,
      );
    } else if (current is SessionReady) {
      final selected = current.allStores.firstWhere(
        (s) => s.storeId == storeId,
        orElse: () => throw const StoreAccessDeniedException(),
      );
      _selectedStoreId = selected.storeId;
      ref.read(selectedStoreIdProvider.notifier).setStoreId(_selectedStoreId);
      state = SessionReady(
        user: current.user,
        selectedStore: selected,
        allStores: current.allStores,
      );
    }
  }

  Future<void> signOut() async {
    _selectedStoreId = null;
    ref.read(selectedStoreIdProvider.notifier).setStoreId(null);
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
