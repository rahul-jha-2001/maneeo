import 'package:flutter/foundation.dart';

/// Outcome of attempting to recover a conflicted draft.
@immutable
class RecoveryResult {
  const RecoveryResult({
    required this.originalBillId,
    required this.recoveredBillId,
    required this.conflictOperationId,
    this.alreadyRecovered = false,
  });

  final String originalBillId;
  final String recoveredBillId;
  final String conflictOperationId;
  final bool alreadyRecovered;
}

/// Classifies a draft-sync conflict or rejection.
enum DraftConflictKind {
  ownership,
  inactiveProduct,
  inactiveOption,
  priceChanged,
  version,
}

@immutable
class DraftConflict {
  const DraftConflict({required this.kind, this.affectedLineIds = const []});

  final DraftConflictKind kind;
  final List<String> affectedLineIds;
}

/// Atomic recovered-draft construction. Real transactional wiring lives in the
/// outbox store; this class exposes the pure recovery rules and idempotency
/// marker so they can be tested without a database.
class DraftConflictRecovery {
  const DraftConflictRecovery();

  /// Returns the prefixed label, prefixing only once.
  String recoveredLabel(String previousLabel) {
    final trimmed = previousLabel.trim();
    if (trimmed.startsWith('Recovered ')) return trimmed;
    return 'Recovered $trimmed'.trim();
  }

  /// Whether a recovery marker already exists for this conflict.
  bool isAlreadyRecovered(String? existingRecoveredBillId) =>
      existingRecoveredBillId != null && existingRecoveredBillId.isNotEmpty;
}
