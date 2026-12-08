import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/customer.dart';
import '../../core/realtime.dart';
import '../tickets/providers.dart' show apiOf;

final customersProvider = FutureProvider.autoDispose.family<List<Customer>, String>((ref, query) async {
  refreshOn(ref, 'customers');
  final response = await apiOf(ref).get('/api/customers', query: {
    if (query.isNotEmpty) 'q': query,
    'limit': '200',
  });
  return (response['customers'] as List)
      .map((row) => Customer.fromJson(row as Map<String, dynamic>))
      .toList();
});

final customerDetailProvider = FutureProvider.autoDispose.family<Customer, String>((ref, id) async {
  refreshOn(ref, 'customers');
  final response = await apiOf(ref).get('/api/customers/$id');
  return Customer.fromJson(response['customer'] as Map<String, dynamic>);
});
