class StoreMembershipSummary {
  const StoreMembershipSummary({
    required this.storeId,
    required this.storeName,
    required this.role,
    required this.createdAt,
  });

  final String storeId;
  final String storeName;
  final String role;
  final DateTime createdAt;

  factory StoreMembershipSummary.fromJson(Map<String, dynamic> json) {
    return StoreMembershipSummary(
      storeId: json['store_id'] as String,
      storeName: json['store_name'] as String,
      role: json['role'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'store_id': storeId,
    'store_name': storeName,
    'role': role,
    'created_at': createdAt.toIso8601String(),
  };
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.firebaseUid,
    required this.phoneNumber,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String firebaseUid;
  final String phoneNumber;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      firebaseUid: json['firebase_uid'] as String,
      phoneNumber: json['phone_number'] as String,
      isActive: json['is_active'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'firebase_uid': firebaseUid,
    'phone_number': phoneNumber,
    'is_active': isActive,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };
}

class BootstrapResponse {
  const BootstrapResponse({
    required this.user,
    required this.stores,
    this.isNewUser = false,
  });

  final UserProfile user;
  final List<StoreMembershipSummary> stores;
  final bool isNewUser;

  factory BootstrapResponse.fromJson(Map<String, dynamic> json) {
    return BootstrapResponse(
      user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
      stores: (json['stores'] as List<dynamic>)
          .map(
            (e) => StoreMembershipSummary.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      isNewUser: json['is_new_user'] as bool? ?? false,
    );
  }
}
