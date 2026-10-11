import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';

class RemoteCustomerRepository implements CustomerRepository {
  RemoteCustomerRepository({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<Customer?> lookupByPhone(String e164Phone) async {
    try {
      final response = await apiClient.get(
        '/api/v1/customers/lookup',
        queryParams: {'phone_number': e164Phone},
      );
      if (response is Map<String, dynamic>) {
        return Customer.fromJson(response);
      }
      return null;
    } on CustomerNotFoundException {
      return null;
    } on NotFoundException catch (e) {
      if (e.code == 'customer_not_found') {
        return null;
      }
      rethrow;
    }
  }
}
