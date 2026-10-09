import 'dart:async';

import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:uuid/uuid.dart';

class RemoteBillingRepository implements BillingRepository {
  RemoteBillingRepository({required this.apiClient, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final ApiClient apiClient;
  final Uuid _uuid;

  final Map<String, int> _knownVersions = {};
  final Map<String, String> _lineBillMap = {};

  @override
  Stream<List<Bill>> watchDrafts() {
    return Stream.fromFuture(listDrafts());
  }

  @override
  Future<List<Bill>> listDrafts() async {
    final response = await apiClient.get(
      '/api/v1/bills',
      queryParams: {'status': 'draft', 'limit': '50'},
    );

    if (response is Map<String, dynamic> && response['items'] is List) {
      final items = response['items'] as List<dynamic>;
      return items
          .map((json) => _mapBillFromJson(json as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  @override
  Future<Bill?> getById(String id) async {
    try {
      final response = await apiClient.get('/api/v1/bills/$id');
      if (response is Map<String, dynamic>) {
        return _mapBillFromJson(response);
      }
      return null;
    } on NotFoundException {
      return null;
    }
  }

  @override
  Future<Bill> createDraft({String? idempotencyKey}) async {
    final key = idempotencyKey ?? _uuid.v4();
    final response = await apiClient.post(
      '/api/v1/bills',
      body: <String, dynamic>{},
      idempotencyKey: key,
    );
    return _mapBillFromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? _uuid.v4();
    final body = {
      'product_id': input.product.id,
      'selling_option_id': input.sellingOption.id,
      'base_quantity': input.baseQuantity,
    };

    return _executeWithVersionRecovery(
      billId: input.billId,
      explicitVersion: billVersion,
      action: (version) async {
        final response = await apiClient.post(
          '/api/v1/bills/${input.billId}/lines',
          body: body,
          idempotencyKey: key,
          ifMatch: version,
        );
        return _mapBillFromJson(response as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Bill> updateLineQuantity({
    String? billId,
    required String lineId,
    required int baseQuantity,
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final resolvedBillId = billId ?? _lineBillMap[lineId];
    if (resolvedBillId == null) {
      throw const NotFoundException('Could not determine bill for line.');
    }

    final key = idempotencyKey ?? _uuid.v4();
    final body = {'base_quantity': baseQuantity};

    return _executeWithVersionRecovery(
      billId: resolvedBillId,
      explicitVersion: billVersion,
      action: (version) async {
        final response = await apiClient.patch(
          '/api/v1/bills/$resolvedBillId/lines/$lineId',
          body: body,
          idempotencyKey: key,
          ifMatch: version,
        );
        return _mapBillFromJson(response as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Bill> removeLine(
    String lineId, {
    String? billId,
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final resolvedBillId = billId ?? _lineBillMap[lineId];
    if (resolvedBillId == null) {
      throw const NotFoundException('Could not determine bill for line.');
    }

    final key = idempotencyKey ?? _uuid.v4();

    return _executeWithVersionRecovery(
      billId: resolvedBillId,
      explicitVersion: billVersion,
      action: (version) async {
        final response = await apiClient.delete(
          '/api/v1/bills/$resolvedBillId/lines/$lineId',
          idempotencyKey: key,
          ifMatch: version,
        );
        return _mapBillFromJson(response as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Bill> completeBill(
    String billId, {
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? _uuid.v4();

    return _executeWithVersionRecovery(
      billId: billId,
      explicitVersion: billVersion,
      action: (version) async {
        final response = await apiClient.post(
          '/api/v1/bills/$billId/complete',
          idempotencyKey: key,
          ifMatch: version,
        );
        return _mapBillFromJson(response as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Bill> cancelDraft(
    String billId, {
    int? billVersion,
    String? idempotencyKey,
  }) async {
    final key = idempotencyKey ?? _uuid.v4();

    return _executeWithVersionRecovery(
      billId: billId,
      explicitVersion: billVersion,
      action: (version) async {
        final response = await apiClient.post(
          '/api/v1/bills/$billId/cancel',
          idempotencyKey: key,
          ifMatch: version,
        );
        return _mapBillFromJson(response as Map<String, dynamic>);
      },
    );
  }

  Future<T> _executeWithVersionRecovery<T>({
    required String billId,
    required Future<T> Function(int version) action,
    int? explicitVersion,
  }) async {
    final version = await _resolveBillVersion(billId, explicitVersion);
    try {
      return await action(version);
    } on VersionConflictException {
      _knownVersions.remove(billId);
      try {
        await getById(billId);
      } catch (_) {}
      rethrow;
    }
  }

  Future<int> _resolveBillVersion(String billId, int? explicitVersion) async {
    if (explicitVersion != null) {
      _knownVersions[billId] = explicitVersion;
      return explicitVersion;
    }
    final cached = _knownVersions[billId];
    if (cached != null) return cached;

    final bill = await getById(billId);
    if (bill != null) {
      _knownVersions[billId] = bill.version;
      return bill.version;
    }
    return 1;
  }

  Bill _mapBillFromJson(Map<String, dynamic> json) {
    final statusStr = json['status'] as String;
    final status = switch (statusStr) {
      'draft' => BillStatus.draft,
      'completed' => BillStatus.completed,
      'cancelled' => BillStatus.cancelled,
      _ => BillStatus.draft,
    };

    final billId = json['id'] as String;
    final version = json['version'] as int? ?? 1;
    _knownVersions[billId] = version;

    final rawLines = json['lines'] as List<dynamic>? ?? [];
    final lines = rawLines.map((lineJson) {
      final line = _mapBillLineFromJson(lineJson as Map<String, dynamic>);
      _lineBillMap[line.id] = billId;
      return line;
    }).toList();

    return Bill(
      id: billId,
      number: json['number'] as int,
      status: status,
      lines: lines,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String)
          : null,
      version: version,
    );
  }

  BillLine _mapBillLineFromJson(Map<String, dynamic> json) {
    return BillLine(
      id: json['id'] as String,
      billId: json['bill_id'] as String,
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      sellingOptionId: json['selling_option_id'] as String,
      sellingOptionLabel: json['selling_option_label'] as String,
      baseUnitsPerInputUnit: json['base_units_per_input_unit'] as int,
      baseQuantity: json['base_quantity'] as int,
      unitPricePaise: json['unit_price_paise'] as int,
      pricedBaseQuantity: json['priced_base_quantity'] as int,
      lineTotalPaise: json['line_total_paise'] as int,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
