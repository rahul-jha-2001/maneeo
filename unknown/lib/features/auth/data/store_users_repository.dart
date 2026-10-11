import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/auth/domain/auth_models.dart';

abstract interface class StoreUsersRepository {
  Future<String> getJoinCode();
  Future<List<StoreAccessRequestItem>> listAccessRequests({String? status});
  Future<StoreAccessRequestItem> approveAccessRequest(
    String requestId, {
    required List<String> roleCodes,
    required int version,
    required String idempotencyKey,
  });
  Future<StoreAccessRequestItem> rejectAccessRequest(
    String requestId, {
    required int version,
    required String idempotencyKey,
  });
  Future<List<StaffMembershipItem>> listMemberships();
  Future<StaffMembershipItem> updateMembership(
    String membershipId, {
    List<String>? roleCodes,
    String? status,
    required int version,
    required String idempotencyKey,
  });
}

class RemoteStoreUsersRepository implements StoreUsersRepository {
  const RemoteStoreUsersRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<String> getJoinCode() async {
    final response = await apiClient.get(
      '/api/v1/stores/current/join-code',
      includeStoreContext: true,
    );
    final data = response as Map<String, dynamic>;
    return data['join_code'] as String;
  }

  @override
  Future<List<StoreAccessRequestItem>> listAccessRequests({
    String? status,
  }) async {
    final queryParams = <String, String>{};
    if (status != null) {
      queryParams['status'] = status;
    }
    final response = await apiClient.get(
      '/api/v1/stores/current/access-requests',
      queryParams: queryParams.isNotEmpty ? queryParams : null,
      includeStoreContext: true,
    );
    final list = response as List<dynamic>;
    return list
        .map((e) => StoreAccessRequestItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<StoreAccessRequestItem> approveAccessRequest(
    String requestId, {
    required List<String> roleCodes,
    required int version,
    required String idempotencyKey,
  }) async {
    final response = await apiClient.post(
      '/api/v1/stores/current/access-requests/$requestId/approve',
      body: {'role_codes': roleCodes},
      ifMatch: version,
      idempotencyKey: idempotencyKey,
      includeStoreContext: true,
    );
    return StoreAccessRequestItem.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<StoreAccessRequestItem> rejectAccessRequest(
    String requestId, {
    required int version,
    required String idempotencyKey,
  }) async {
    final response = await apiClient.post(
      '/api/v1/stores/current/access-requests/$requestId/reject',
      ifMatch: version,
      idempotencyKey: idempotencyKey,
      includeStoreContext: true,
    );
    return StoreAccessRequestItem.fromJson(response as Map<String, dynamic>);
  }

  @override
  Future<List<StaffMembershipItem>> listMemberships() async {
    final response = await apiClient.get(
      '/api/v1/stores/current/memberships',
      includeStoreContext: true,
    );
    final list = response as List<dynamic>;
    return list
        .map((e) => StaffMembershipItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<StaffMembershipItem> updateMembership(
    String membershipId, {
    List<String>? roleCodes,
    String? status,
    required int version,
    required String idempotencyKey,
  }) async {
    final body = <String, dynamic>{};
    if (roleCodes != null) {
      body['role_codes'] = roleCodes;
    }
    if (status != null) {
      body['status'] = status;
    }

    final response = await apiClient.patch(
      '/api/v1/stores/current/memberships/$membershipId',
      body: body,
      ifMatch: version,
      idempotencyKey: idempotencyKey,
      includeStoreContext: true,
    );
    return StaffMembershipItem.fromJson(response as Map<String, dynamic>);
  }
}
