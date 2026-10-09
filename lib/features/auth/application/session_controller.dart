import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/core/providers/repository_providers.dart';
import 'package:unknown/features/auth/data/auth_gateway.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';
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

class SessionNeedsInitialStore extends SessionState {
  const SessionNeedsInitialStore({
    required this.phoneNumber,
    this.isSubmitting = false,
    this.error,
  });

  final String? phoneNumber;
  final bool isSubmitting;
  final AppException? error;

  SessionNeedsInitialStore copyWith({bool? isSubmitting, AppException? error}) {
    return SessionNeedsInitialStore(
      phoneNumber: phoneNumber,
      isSubmitting: isSubmitting ?? this.isSubmitting,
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

  String? get currentStoreId => _selectedStoreId;

  @override
  SessionState build() {
    ref.onDispose(() {
      _authSubscription?.cancel();
    });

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
  }

  Future<void> bootstrap() async {
    if (_isBootstrapping) return;
    _isBootstrapping = true;
    state = const SessionInitializing();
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
    } on InitialStoreRequiredException {
      state = SessionNeedsInitialStore(
        phoneNumber: _authGateway.currentPhoneNumber,
      );
    } on AppException catch (e) {
      state = SessionError(error: e);
    } catch (e) {
      state = SessionError(error: UnexpectedServerException(e.toString()));
    } finally {
      _isBootstrapping = false;
    }
  }

  Future<void> createInitialStore(String storeName) async {
    final current = state;
    if (current is! SessionNeedsInitialStore) return;

    final trimmed = storeName.trim();
    if (trimmed.isEmpty) {
      state = current.copyWith(
        error: const ValidationException('Store name cannot be empty.'),
      );
      return;
    }

    state = current.copyWith(isSubmitting: true, error: null);
    try {
      final key = _uuid.v4();
      final responseData = await _apiClient.post(
        '/api/v1/auth/bootstrap',
        body: {'store_name': trimmed},
        idempotencyKey: key,
        includeStoreContext: false,
      );

      final bootstrap = BootstrapResponse.fromJson(
        responseData as Map<String, dynamic>,
      );
      _handleBootstrapSuccess(bootstrap);
    } on AppException catch (e) {
      state = current.copyWith(isSubmitting: false, error: e);
    } catch (e) {
      state = current.copyWith(
        isSubmitting: false,
        error: UnexpectedServerException(e.toString()),
      );
    }
  }

  void _handleBootstrapSuccess(BootstrapResponse bootstrap) {
    if (bootstrap.stores.isEmpty) {
      state = SessionNeedsInitialStore(phoneNumber: bootstrap.user.phoneNumber);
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
}
