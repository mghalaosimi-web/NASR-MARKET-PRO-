// Generates sample supermarket sale receipts for visual inspection.
import 'dart:io';

import 'package:abdulmalik_erp/src/core/pos_models.dart';
import 'package:abdulmalik_erp/src/core/shop.dart';
import 'package:abdulmalik_erp/src/features/receipts/receipt_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final detail = SaleDetail({
    'sale': {
      'id': 'sale-visual-001',
      'number': 1042,
      'subtotalCents': 12500,
      'discountCents': 500,
      'totalCents': 12000,
      'paidCents': 12000,
      'returnedCents': 0,
      'dueCents': 0,
      'itemsCount': 2,
      'createdAt': DateTime.utc(2026, 12, 10, 12).toIso8601String(),
      'userName': 'أمين الصندوق',
    },
    'items': [
      {'id': 'line-1', 'productId': 'p-1', 'name': 'أرز بسمتي 5 كجم', 'qty': 1, 'unitPriceCents': 7500, 'costCents': 3000},
      {'id': 'line-2', 'productId': 'p-2', 'name': 'مياه شرب 600 مل', 'qty': 1, 'unitPriceCents': 5000, 'costCents': 1500},
    ],
    'payments': [
      {'type': 'sale', 'amountCents': 12000, 'method': 'cash'},
    ],
  });

  final shop = ShopProfile({
    'name': 'أسواق نصر',
    'phone': '+967 777 000 000',
    'address': 'حجة، اليمن',
    'branchName': 'الفرع الرئيسي',
    'receiptTerms': 'يرجى الاحتفاظ بالفاتورة للمراجعة.',
    'receiptPaper': '80mm',
  });

  test('render supermarket sale receipts', () async {
    await initializeDateFormatting('ar');
    Directory('test_visual/shots').createSync(recursive: true);
    for (final paper in ['80mm', '58mm', 'a5']) {
      File('test_visual/shots/sale_receipt_$paper.pdf')
          .writeAsBytesSync(await buildSalePdf(detail, shop, paper: paper));
    }
  });
}
