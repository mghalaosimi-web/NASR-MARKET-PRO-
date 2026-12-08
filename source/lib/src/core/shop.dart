import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'format.dart';
import 'branding.dart';
import 'realtime.dart';

class ShopProfile {
  ShopProfile(Map<String, dynamic> j)
      : _raw = j,
        name = j['name'] as String? ?? '',
        phone = j['phone'] as String?,
        address = j['address'] as String?,
        branchName = j['branchName'] as String?,
        logo = j['logoBase64'] == null ? null : base64.decode(j['logoBase64'] as String),
        receiptTerms = j['receiptTerms'] as String? ?? '',
        branding = CustomerBrand.fromJson(Map<String, dynamic>.from(j['branding'] as Map? ?? const {})),
        receiptPaper = j['receiptPaper'] as String? ?? '80mm',
        pickupHours = Map<String, dynamic>.from(j['pickupHours'] as Map? ?? defaultPickupHours),
        ;

  final String name;
  final String? phone;
  final String? address;
  final String? branchName;
  final Uint8List? logo;
  final String receiptTerms;
  final CustomerBrand branding;
  final String receiptPaper;
  final Map<String, dynamic> pickupHours;
  late final bool cashierCanDiscount = _raw['cashierCanDiscount'] as bool? ?? true;
  late final bool allowNegativeStock = _raw['allowNegativeStock'] as bool? ?? true;
  final Map<String, dynamic> _raw;

}

final shopProvider = FutureProvider.autoDispose<ShopProfile>((ref) async {
  refreshOn(ref, 'shop');
  ref.keepAlive();
  return ShopProfile(await apiOf(ref).get('/api/shop'));
});
