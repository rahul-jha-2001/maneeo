import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/payment_profile_repository.dart';
import 'package:unknown/features/billing/domain/payment_profile.dart';

class RemotePaymentProfileRepository implements PaymentProfileRepository {
  RemotePaymentProfileRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<StorePaymentProfile> getProfile() async {
    final response = await apiClient.get('/api/v1/store-payment-profile');
    if (response is Map<String, dynamic>) {
      return StorePaymentProfile.fromJson(response);
    }
    return const StorePaymentProfile(version: 0);
  }

  @override
  Future<StorePaymentProfile> updateProfile({
    required int expectedVersion,
    required String? upiVpa,
    required String? upiPayeeName,
    required String idempotencyKey,
  }) async {
    final trimmedVpa = upiVpa?.trim();
    final trimmedName = upiPayeeName?.trim();
    final body = {
      'upi_vpa': trimmedVpa != null && trimmedVpa.isNotEmpty
          ? trimmedVpa
          : null,
      'upi_payee_name': trimmedName != null && trimmedName.isNotEmpty
          ? trimmedName
          : null,
    };
    final response = await apiClient.put(
      '/api/v1/store-payment-profile',
      body: body,
      ifMatch: expectedVersion,
      idempotencyKey: idempotencyKey,
    );
    return StorePaymentProfile.fromJson(response as Map<String, dynamic>);
  }
}
