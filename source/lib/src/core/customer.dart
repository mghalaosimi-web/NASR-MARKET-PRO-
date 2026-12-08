import 'format.dart';

class Customer {
  Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.whatsapp,
    this.notes,
    this.salesCount = 0,
    this.lastSaleAt,
    this.balanceCents = 0,
  });

  factory Customer.fromJson(Map<String, dynamic> json) => Customer(
        id: json['id'] as String,
        name: json['name'] as String,
        phone: json['phone'] as String,
        whatsapp: json['whatsapp'] as String?,
        notes: json['notes'] as String?,
        salesCount: json['salesCount'] as int? ?? 0,
        lastSaleAt: parseDate(json['lastSaleAt']),
        balanceCents: json['balanceCents'] as int? ?? 0,
      );

  final String id;
  final String name;
  final String phone;
  final String? whatsapp;
  final String? notes;
  final int salesCount;
  final DateTime? lastSaleAt;
  final int balanceCents;
}
