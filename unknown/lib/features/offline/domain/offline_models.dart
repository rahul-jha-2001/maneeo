import 'package:unknown/features/auth/domain/auth_models.dart';

/// The local persistence state of a draft bill.
///
/// `local` and `pending` are both editable; `conflicted` is preserved for review
/// but not editable until a recovered copy is built; `synced` has no pending
/// work and current server fields.
enum DraftSyncState {
  local,
  pending,
  synced,
  conflicted;

  static DraftSyncState fromWire(String value) =>
      DraftSyncState.values.byName(value);

  String get wireValue => name;
}

/// The six draft commands the local-first billing workspace can enqueue.
enum DraftOperationType {
  create,
  rename,
  addLine,
  changeQuantity,
  removeLine,
  cancel;

  String get wireValue => switch (this) {
    DraftOperationType.create => 'create',
    DraftOperationType.rename => 'rename',
    DraftOperationType.addLine => 'add_line',
    DraftOperationType.changeQuantity => 'change_quantity',
    DraftOperationType.removeLine => 'remove_line',
    DraftOperationType.cancel => 'cancel',
  };

  static DraftOperationType fromWire(String value) {
    for (final type in DraftOperationType.values) {
      if (type.wireValue == value) return type;
    }
    throw FormatException('Unknown draft operation type "$value"');
  }
}

/// The outbox lifecycle of one operation.
enum DraftRetryState {
  pending,
  sending,
  acknowledged,
  blocked,
  superseded;

  static DraftRetryState fromWire(String value) =>
      DraftRetryState.values.byName(value);

  String get wireValue => name;
}

/// Whether local writes are currently permitted for the cached store.
enum OfflineAccess {
  /// Within the cached authorization window and the membership is active.
  writable,

  /// Cached data is readable, but the 24-hour window has passed.
  readOnlyExpired,

  /// No usable cached authorization exists for the signed-in identity.
  unavailable,
}

/// The installation's persistent identity and next device sequence.
class DeviceIdentity {
  const DeviceIdentity({
    required this.deviceId,
    required this.nextSequence,
    required this.createdAt,
  });

  /// A random UUID that is stable across sign-in/sign-out and app restarts.
  final String deviceId;

  /// The next device sequence to allocate; sequences are positive and strictly
  /// increasing per installation.
  final int nextSequence;

  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceIdentity &&
          deviceId == other.deviceId &&
          nextSequence == other.nextSequence &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(deviceId, nextSequence, createdAt);
}

/// The backend bootstrap's bounded authorization for the selected store.
///
/// Contains only identifiers, display data, roles, and permission codes; the
/// device never extends [validUntil].
class OfflineAuthorization {
  const OfflineAuthorization({
    required this.user,
    required this.membership,
    required this.validatedAt,
    required this.validUntil,
  });

  final UserProfile user;
  final StoreMembershipSummary membership;
  final DateTime validatedAt;
  final DateTime validUntil;

  String get firebaseUid => user.firebaseUid;
  String get userId => user.id;
  String get storeId => membership.storeId;

  /// A write is allowed strictly before [validUntil]; at the boundary it has
  /// expired.
  bool isExpiredAt(DateTime now) => !now.isBefore(validUntil);

  /// A timestamp in the future cannot be trusted as a valid server response.
  bool hasFutureValidationAt(DateTime now) => now.isBefore(validatedAt);

  bool can(String permission) => membership.can(permission);

  Map<String, dynamic> toJson() => {
    'user': user.toJson(),
    'membership': membership.toJson(),
    'validated_at': validatedAt.toIso8601String(),
    'valid_until': validUntil.toIso8601String(),
  };

  factory OfflineAuthorization.fromJson(Map<String, dynamic> json) {
    return OfflineAuthorization(
      user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
      membership: StoreMembershipSummary.fromJson(
        json['membership'] as Map<String, dynamic>,
      ),
      validatedAt: DateTime.parse(json['validated_at'] as String),
      validUntil: DateTime.parse(json['valid_until'] as String),
    );
  }
}

/// A validated command ready to be applied to the local draft projection.
sealed class DraftCommand {
  const DraftCommand();

  DraftOperationType get type;

  /// The bill this command targets.
  String get billId;

  /// The wire payload fields for this operation.
  Map<String, dynamic> toPayloadJson();
}

final class CreateDraftCommand extends DraftCommand {
  const CreateDraftCommand({required this.billId, this.displayName});

  @override
  final String billId;

  final String? displayName;

  @override
  DraftOperationType get type => DraftOperationType.create;

  @override
  Map<String, dynamic> toPayloadJson() => {'display_name': displayName};
}

final class RenameDraftCommand extends DraftCommand {
  const RenameDraftCommand({required this.billId, this.displayName});

  @override
  final String billId;

  final String? displayName;

  @override
  DraftOperationType get type => DraftOperationType.rename;

  @override
  Map<String, dynamic> toPayloadJson() => {'display_name': displayName};
}

final class AddLineCommand extends DraftCommand {
  const AddLineCommand({
    required this.billId,
    required this.lineId,
    required this.productId,
    required this.sellingOptionId,
    required this.baseQuantity,
  });

  @override
  final String billId;

  final String lineId;
  final String productId;
  final String sellingOptionId;
  final int baseQuantity;

  @override
  DraftOperationType get type => DraftOperationType.addLine;

  @override
  Map<String, dynamic> toPayloadJson() => {
    'line_id': lineId,
    'product_id': productId,
    'selling_option_id': sellingOptionId,
    'base_quantity': baseQuantity,
  };
}

final class ChangeQuantityCommand extends DraftCommand {
  const ChangeQuantityCommand({
    required this.billId,
    required this.lineId,
    required this.baseQuantity,
  });

  @override
  final String billId;

  final String lineId;
  final int baseQuantity;

  @override
  DraftOperationType get type => DraftOperationType.changeQuantity;

  @override
  Map<String, dynamic> toPayloadJson() => {
    'line_id': lineId,
    'base_quantity': baseQuantity,
  };
}

final class RemoveLineCommand extends DraftCommand {
  const RemoveLineCommand({required this.billId, required this.lineId});

  @override
  final String billId;

  final String lineId;

  @override
  DraftOperationType get type => DraftOperationType.removeLine;

  @override
  Map<String, dynamic> toPayloadJson() => {'line_id': lineId};
}

final class CancelDraftCommand extends DraftCommand {
  const CancelDraftCommand({required this.billId});

  @override
  final String billId;

  @override
  DraftOperationType get type => DraftOperationType.cancel;

  @override
  Map<String, dynamic> toPayloadJson() => const {};
}

/// Why a draft synchronization run was requested.
///
/// The reason is informational and controls which upstream check follows a run;
/// connectivity is only a scheduling hint and never an acknowledgement.
enum DraftSyncReason {
  /// Application launch or process start.
  launch,

  /// Foreground resume.
  resume,

  /// Entry into the Billing workspace.
  billingEntry,

  /// A connectivity-restored hint while a request was idle.
  connectivityRestored,

  /// A new local draft operation was committed.
  localMutation,

  /// The cashier explicitly pressed `Retry sync`.
  manualRetry,

  /// Checkout requires the active draft to be synchronized first.
  checkout,
}

/// One immutable draft operation as it appears on the draft-sync wire.
///
/// Built from a persisted outbox row; the same stable operation id and device
/// sequence are reused on every retry so the backend can deduplicate.
class DraftOutboxOperation {
  const DraftOutboxOperation({
    required this.operationId,
    required this.storeId,
    required this.billId,
    required this.deviceId,
    required this.deviceSequence,
    required this.type,
    required this.baseVersion,
    required this.payload,
    required this.occurredAt,
  });

  final String operationId;
  final String storeId;
  final String billId;
  final String deviceId;
  final int deviceSequence;
  final DraftOperationType type;

  /// `null` for `create`; otherwise the projected version the operation targets.
  final int? baseVersion;

  final Map<String, dynamic> payload;

  /// Device diagnostic timestamp; never an ordering authority.
  final DateTime occurredAt;

  Map<String, dynamic> toJson() => {
    'operation_id': operationId,
    'bill_id': billId,
    'device_id': deviceId,
    'device_sequence': deviceSequence,
    'type': type.wireValue,
    'base_version': baseVersion,
    'occurred_at': occurredAt.toUtc().toIso8601String(),
    'payload': payload,
  };
}

/// The locally-committed outcome of one atomic draft mutation.
class LocalMutationResult {
  const LocalMutationResult({
    required this.billId,
    required this.operationId,
    required this.deviceSequence,
    required this.baseVersion,
    required this.projectedServerVersion,
  });

  final String billId;
  final String operationId;
  final int deviceSequence;

  /// `null` for create; otherwise the projected version this operation was
  /// applied against.
  final int? baseVersion;

  /// The version expected after this operation.
  final int projectedServerVersion;
}

/// A local draft command was refused before any effect was committed.
class OfflineOperationException implements Exception {
  const OfflineOperationException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'OfflineOperationException($code): $message';
}
