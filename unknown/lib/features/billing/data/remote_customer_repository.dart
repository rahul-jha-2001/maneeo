import 'package:unknown/core/errors/app_exception.dart';
import 'package:unknown/core/network/api_client.dart';
import 'package:unknown/features/billing/data/customer_repository.dart';
import 'package:unknown/features/billing/domain/bill.dart';
import 'package:unknown/features/customers/domain/customer_summary.dart';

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

  @override
  Future<CustomerPage> listCustomers(CustomerDirectoryQuery query) async {
    final response = await apiClient.get(
      '/api/v1/customers',
      queryParams: query.toQueryParameters(),
    );
    if (response is Map<String, dynamic>) {
      final itemsRaw = response['items'] as List<dynamic>? ?? const [];
      final items = itemsRaw
          .map((json) => CustomerSummary.fromJson(json as Map<String, dynamic>))
          .toList(growable: false);
      return CustomerPage(
        items: items,
        nextCursor: response['next_cursor'] as String?,
      );
    }
    return const CustomerPage(items: []);
  }

  @override
  Future<CustomerSummary> getCustomerSummary(String customerId) async {
    try {
      final response = await apiClient.get('/api/v1/customers/$customerId');
      if (response is Map<String, dynamic>) {
        return CustomerSummary.fromJson(response);
      }
      throw const NotFoundException('Customer not found');
    } on CustomerNotFoundException catch (error) {
      throw NotFoundException(error.message, code: error.code);
    }
  }
}
