import 'dart:async';

import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/models/quantity.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/billing_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/inventory/domain/product.dart';
import 'package:unknown/features/billing/domain/checkout.dart';

class RemoteBillingRepository
    implements BillingRepository, DraftOwnedCheckoutRepository {
  RemoteBillingRepository({required this.apiClient});

  final ApiClient apiClient;

  /// Remote-only: this adapter never owns a durable local working store, so it
  /// exposes no draft stream. The local-first repository is the watcher.
  @override
  Stream<List<Bill>> watchDrafts() => const Stream<List<Bill>>.empty();

  @override
  Stream<Bill?> watchDraft(String billId) => Stream<Bill?>.value(null);

  @override
  Future<BillPage> listDrafts({int limit = 50, String? cursor}) async {
    final queryParams = <String, String>{
      'status': 'draft',
      'sort': 'updated_at_desc',
      'limit': limit.toString(),
    };
    if (cursor != null && cursor.isNotEmpty) {
      queryParams['cursor'] = cursor;
    }

    final response = await apiClient.get(
      '/api/v1/bills',
      queryParams: queryParams,
    );

    if (response is Map<String, dynamic>) {
      final itemsRaw = response['items'] as List<dynamic>? ?? const [];
      final items = itemsRaw
          .map((json) => _mapBillFromJson(json as Map<String, dynamic>))
          .toList(growable: false);
      final nextCursor = response['next_cursor'] as String?;
      return BillPage(items: items, nextCursor: nextCursor);
    }

    return const BillPage(items: []);
  }

  @override
  Future<BillPage> listBills({
    BillHistoryQuery query = const BillHistoryQuery(),
  }) async {
    final queryParams = <String, String>{
      ...query.toQueryParameters(),
      'sort': 'number_desc',
    };

    final response = await apiClient.get(
      '/api/v1/bills',
      queryParams: queryParams,
    );

    if (response is Map<String, dynamic>) {
      final itemsRaw = response['items'] as List<dynamic>? ?? const [];
      final items = itemsRaw
          .map((json) => _mapBillFromJson(json as Map<String, dynamic>))
          .toList(growable: false);
      final nextCursor = response['next_cursor'] as String?;
      return BillPage(items: items, nextCursor: nextCursor);
    }

    return const BillPage(items: []);
  }

  @override
  Future<Bill?> getById(String billId) async {
    try {
      final response = await apiClient.get('/api/v1/bills/$billId');
      if (response is Map<String, dynamic>) {
        return _mapBillFromJson(response);
      }
      return null;
    } on NotFoundException {
      return null;
    }
  }

  @override
  Future<Bill> createDraft({required String idempotencyKey}) async {
    final response = await apiClient.post(
      '/api/v1/bills',
      body: <String, dynamic>{},
      idempotencyKey: idempotencyKey,
    );
    return _mapBillFromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Bill> renameDraft({
    required String billId,
    required int billVersion,
    required String? displayName,
    required String idempotencyKey,
  }) async {
    final trimmed = displayName?.trim();
    final body = <String, dynamic>{
      'display_name': trimmed != null && trimmed.isNotEmpty ? trimmed : null,
    };

    final response = await apiClient.patch(
      '/api/v1/bills/$billId',
      body: body,
      ifMatch: billVersion,
      idempotencyKey: idempotencyKey,
    );
    return _mapBillFromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Bill> addLine(
    AddBillLine input, {
    required int billVersion,
    required String idempotencyKey,
  }) async {
    final body = {
      'product_id': input.product.id,
      'selling_option_id': input.sellingOption.id,
      'base_quantity': input.baseQuantity,
    };

    final response = await apiClient.post(
      '/api/v1/bills/${input.billId}/lines',
      body: body,
      ifMatch: billVersion,
      idempotencyKey: idempotencyKey,
    );
    return _mapBillFromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Bill> updateLineQuantity({
    required String billId,
    required int billVersion,
    required String lineId,
    required int baseQuantity,
    String? sellingOptionId,
    required String idempotencyKey,
  }) async {
    final body = {
      'base_quantity': baseQuantity,
      'selling_option_id': ?sellingOptionId,
    };

    final response = await apiClient.patch(
      '/api/v1/bills/$billId/lines/$lineId',
      body: body,
      ifMatch: billVersion,
      idempotencyKey: idempotencyKey,
    );
    return _mapBillFromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Bill> removeLine({
    required String billId,
    required int billVersion,
    required String lineId,
    required String idempotencyKey,
  }) async {
    final response = await apiClient.delete(
      '/api/v1/bills/$billId/lines/$lineId',
      ifMatch: billVersion,
      idempotencyKey: idempotencyKey,
    );
    return _mapBillFromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Bill> cancelDraft({
    required String billId,
    required int billVersion,
    required String idempotencyKey,
  }) async {
    final response = await apiClient.post(
      '/api/v1/bills/$billId/cancel',
      ifMatch: billVersion,
      idempotencyKey: idempotencyKey,
    );
    return _mapBillFromJson(response as Map<String, dynamic>);
  }

  @override
  Future<Bill> checkout({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
  }) {
    return checkoutOwnedDraft(
      billId: billId,
      billVersion: billVersion,
      request: request,
      idempotencyKey: idempotencyKey,
      deviceId: null,
      draftSequence: null,
    );
  }

  @override
  Future<Bill> checkoutOwnedDraft({
    required String billId,
    required int billVersion,
    required CheckoutRequest request,
    required String idempotencyKey,
    required String? deviceId,
    required int? draftSequence,
  }) async {
    final headers = <String, String>{
      'X-Device-ID': ?deviceId,
      'X-Draft-Sequence': ?draftSequence?.toString(),
    };
    final response = await apiClient.post(
      '/api/v1/bills/$billId/checkout',
      body: request.toJson(),
      ifMatch: billVersion,
      idempotencyKey: idempotencyKey,
      headers: headers.isEmpty ? null : headers,
    );
    return _mapBillFromJson(response as Map<String, dynamic>);
  }

  Bill _mapBillFromJson(Map<String, dynamic> json) =>
      mapBillFromServerJson(json);
}

/// Maps a server bill body (the shape returned by the existing Bills endpoints
/// and by an applied draft-sync result) to the domain [Bill].
Bill mapBillFromServerJson(Map<String, dynamic> json) {
  final linesRaw = json['lines'] as List<dynamic>? ?? const [];
  final lines = linesRaw
      .map((l) => mapBillLineFromServerJson(l as Map<String, dynamic>))
      .toList(growable: false);

  Customer? customer;
  if (json['customer'] is Map<String, dynamic>) {
    customer = Customer.fromJson(json['customer'] as Map<String, dynamic>);
  }

  BillSettlement? settlement;
  if (json['settlement'] is Map<String, dynamic>) {
    settlement = BillSettlement.fromJson(
      json['settlement'] as Map<String, dynamic>,
    );
  }

  return Bill(
    id: json['id'] as String,
    number: json['number'] as int?,
    status: BillStatus.values.byName(json['status'] as String),
    lines: lines,
    createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
    updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    completedAt: json['completed_at'] != null
        ? DateTime.parse(json['completed_at'] as String).toUtc()
        : null,
    serverVersion: json['version'] as int? ?? 1,
    creatorUserId: json['creator_user_id'] as String?,
    ownerDeviceId: json['owner_device_id'] as String?,
    lastDeviceSequence: json['last_device_sequence'] as int?,
    displayName: json['display_name'] as String?,
    customer: customer,
    settlement: settlement,
  );
}

BillLine mapBillLineFromServerJson(Map<String, dynamic> json) {
  final kindStr = json['selling_option_kind'] as String?;
  if (kindStr == null) {
    throw const FormatException('Missing selling_option_kind');
  }
  final sellingOptionKind = SellingOptionKind.fromWire(kindStr);

  final baseUnitStr = json['product_base_unit'] as String?;
  if (baseUnitStr == null) {
    throw const FormatException('Missing product_base_unit');
  }
  final productBaseUnit = BaseUnit.fromWire(baseUnitStr);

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
    createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
    sellingOptionKind: sellingOptionKind,
    productBaseUnit: productBaseUnit,
  );
}
