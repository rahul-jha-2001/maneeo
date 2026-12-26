import 'package:maneeo/features/auth/domain/store_type.dart';
import 'package:maneeo/l10n/app_localizations.dart';

enum StockPolicy {
  allow,
  warn,
  block;

  String get apiValue => name;

  static StockPolicy fromApi(String? value) => switch (value) {
    'allow' => StockPolicy.allow,
    'warn' => StockPolicy.warn,
    'block' => StockPolicy.block,
    _ => StockPolicy.warn,
  };
}

class StoreMembershipSummary {
  const StoreMembershipSummary({
    required this.storeId,
    required this.storeName,
    this.storeType = StoreType.generalRetail,
    required this.isOwner,
    required this.roles,
    required this.permissions,
    required this.membershipStatus,
    required this.membershipVersion,
    required this.createdAt,
    this.stockPolicy = StockPolicy.warn,
  });

  final String storeId;
  final String storeName;
  final StoreType storeType;
  final bool isOwner;
  final Set<String> roles;
  final Set<String> permissions;
  final String membershipStatus;
  final int membershipVersion;
  final DateTime createdAt;
  final StockPolicy stockPolicy;

  bool can(String permission) => isOwner || permissions.contains(permission);

  String get roleBadgeLabel {
    if (isOwner) return 'OWNER';
    if (roles.contains('inventory') && roles.contains('cashier')) {
      return 'INVENTORY + CASHIER';
    }
    if (roles.contains('inventory')) return 'INVENTORY';
    if (roles.contains('cashier')) return 'CASHIER';
    return 'STAFF';
  }

  /// [roleBadgeLabel] in the language of [l10n]. Use this wherever the badge
  /// is shown to the user; [roleBadgeLabel] stays English for logs and tests.
  String roleBadgeLabelFor(AppLocalizations l10n) {
    if (isOwner) return l10n.authBadgeOwner;
    if (roles.contains('inventory') && roles.contains('cashier')) {
      return l10n.authBadgeInventoryCashier;
    }
    if (roles.contains('inventory')) return l10n.authBadgeInventory;
    if (roles.contains('cashier')) return l10n.authBadgeCashier;
    return l10n.authBadgeStaff;
  }

  String get role =>
      isOwner ? 'owner' : (roles.isNotEmpty ? roles.first : 'staff');

  factory StoreMembershipSummary.fromJson(Map<String, dynamic> json) {
    final rawRoles = json['roles'] as List<dynamic>? ?? [];
    final rawPerms = json['permissions'] as List<dynamic>? ?? [];
    final rawStockPolicy = json['stock_policy'];

    return StoreMembershipSummary(
      storeId: json['store_id'] as String,
      storeName: json['store_name'] as String,
      storeType: StoreType.fromApi(
        json['store_type'] as String? ?? StoreType.generalRetail.apiValue,
      ),
      isOwner: json['is_owner'] as bool? ?? (json['role'] == 'owner'),
      roles: rawRoles.map((e) => e.toString()).toSet(),
      permissions: rawPerms.map((e) => e.toString()).toSet(),
      membershipStatus: json['membership_status'] as String? ?? 'active',
      membershipVersion: json['membership_version'] as int? ?? 1,
      createdAt: DateTime.parse(json['created_at'] as String),
      stockPolicy: StockPolicy.fromApi(
        rawStockPolicy is String ? rawStockPolicy : null,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'store_id': storeId,
    'store_name': storeName,
    'store_type': storeType.apiValue,
    'is_owner': isOwner,
    'roles': roles.toList(),
    'permissions': permissions.toList(),
    'membership_status': membershipStatus,
    'membership_version': membershipVersion,
    'created_at': createdAt.toIso8601String(),
    'stock_policy': stockPolicy.apiValue,
  };
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.firebaseUid,
    required this.phoneNumber,
    required this.displayName,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String firebaseUid;
  final String phoneNumber;
  final String displayName;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      firebaseUid: json['firebase_uid'] as String,
      phoneNumber: json['phone_number'] as String,
      displayName: json['display_name'] as String? ?? '',
      isActive: json['is_active'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'firebase_uid': firebaseUid,
    'phone_number': phoneNumber,
    'display_name': displayName,
    'is_active': isActive,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };
}

/// The display name of a role code such as `inventory` or `cashier`.
String roleDisplayName(AppLocalizations l10n, String role) => switch (role) {
  'owner' => l10n.authRoleOwner,
  'inventory' => l10n.authRoleInventory,
  'cashier' => l10n.authRoleCashier,
  _ => l10n.authRoleStaff,
};

/// The uppercase status badge text for an access request [status].
/// Unknown statuses fall back to the uppercased raw value.
String accessRequestStatusLabel(AppLocalizations l10n, String status) =>
    switch (status) {
      'pending' => l10n.authStatusPending,
      'approved' => l10n.authStatusApproved,
      'rejected' => l10n.authStatusRejected,
      'cancelled' => l10n.authStatusCancelled,
      _ => status.toUpperCase(),
    };

class PendingAccessRequestSummary {
  const PendingAccessRequestSummary({
    required this.id,
    required this.storeName,
    required this.status,
    required this.version,
    required this.requestedAt,
    this.decidedAt,
  });

  final String id;
  final String storeName;
  final String status;
  final int version;
  final DateTime requestedAt;
  final DateTime? decidedAt;

  factory PendingAccessRequestSummary.fromJson(Map<String, dynamic> json) {
    return PendingAccessRequestSummary(
      id: json['id'] as String,
      storeName: json['store_name'] as String,
      status: json['status'] as String,
      version: json['version'] as int? ?? 1,
      requestedAt: DateTime.parse(json['requested_at'] as String),
      decidedAt: json['decided_at'] != null
          ? DateTime.parse(json['decided_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'store_name': storeName,
    'status': status,
    'version': version,
    'requested_at': requestedAt.toIso8601String(),
    if (decidedAt != null) 'decided_at': decidedAt!.toIso8601String(),
  };
}

class StoreAccessRequestItem {
  const StoreAccessRequestItem({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.phoneNumber,
    required this.status,
    required this.version,
    required this.requestedAt,
    this.decidedAt,
  });

  final String id;
  final String userId;
  final String displayName;
  final String phoneNumber;
  final String status;
  final int version;
  final DateTime requestedAt;
  final DateTime? decidedAt;

  factory StoreAccessRequestItem.fromJson(Map<String, dynamic> json) {
    return StoreAccessRequestItem(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      displayName: json['display_name'] as String? ?? 'Unknown',
      phoneNumber: json['phone_number'] as String,
      status: json['status'] as String,
      version: json['version'] as int? ?? 1,
      requestedAt: DateTime.parse(json['requested_at'] as String),
      decidedAt: json['decided_at'] != null
          ? DateTime.parse(json['decided_at'] as String)
          : null,
    );
  }
}

class StaffMembershipItem {
  const StaffMembershipItem({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.phoneNumber,
    required this.membershipType,
    required this.status,
    required this.version,
    required this.roles,
    required this.permissions,
    this.approvedByUserId,
    this.approvedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;
  final String displayName;
  final String phoneNumber;
  final String membershipType;
  final String status;
  final int version;
  final Set<String> roles;
  final Set<String> permissions;
  final String? approvedByUserId;
  final DateTime? approvedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isOwner => membershipType == 'owner';
  bool get isActive => status == 'active';
  bool get isSuspended => status == 'suspended';

  factory StaffMembershipItem.fromJson(Map<String, dynamic> json) {
    final rawRoles = json['roles'] as List<dynamic>? ?? [];
    final rawPerms = json['permissions'] as List<dynamic>? ?? [];

    return StaffMembershipItem(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      displayName: json['display_name'] as String? ?? 'Unknown',
      phoneNumber: json['phone_number'] as String,
      membershipType: json['membership_type'] as String,
      status: json['status'] as String,
      version: json['version'] as int? ?? 1,
      roles: rawRoles.map((e) => e.toString()).toSet(),
      permissions: rawPerms.map((e) => e.toString()).toSet(),
      approvedByUserId: json['approved_by_user_id'] as String?,
      approvedAt: json['approved_at'] != null
          ? DateTime.parse(json['approved_at'] as String)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class BootstrapResponse {
  const BootstrapResponse({
    required this.user,
    required this.stores,
    this.pendingAccessRequests = const [],
    this.isNewUser = false,
    this.validatedAt,
    this.offlineValidUntil,
  });

  final UserProfile user;
  final List<StoreMembershipSummary> stores;
  final List<PendingAccessRequestSummary> pendingAccessRequests;
  final bool isNewUser;

  /// When the server validated this session, and the exact instant the cached
  /// authorization expires (24 hours later). The device never extends either.
  final DateTime? validatedAt;
  final DateTime? offlineValidUntil;

  factory BootstrapResponse.fromJson(Map<String, dynamic> json) {
    final rawStores = json['stores'] as List<dynamic>? ?? [];
    final rawRequests = json['pending_access_requests'] as List<dynamic>? ?? [];
    final rawValidatedAt = json['validated_at'] as String?;
    final rawOfflineValidUntil = json['offline_valid_until'] as String?;

    return BootstrapResponse(
      user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
      stores: rawStores
          .map(
            (e) => StoreMembershipSummary.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      pendingAccessRequests: rawRequests
          .map(
            (e) =>
                PendingAccessRequestSummary.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      isNewUser: json['is_new_user'] as bool? ?? false,
      validatedAt: rawValidatedAt == null
          ? null
          : DateTime.parse(rawValidatedAt),
      offlineValidUntil: rawOfflineValidUntil == null
          ? null
          : DateTime.parse(rawOfflineValidUntil),
    );
  }
}
