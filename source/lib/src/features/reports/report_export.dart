import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/file_save.dart';
import '../../core/format.dart';
import '../../core/shop.dart';
import '../../core/spreadsheet.dart';
import '../../widgets/common.dart';

double _p(Object? cents) => ((cents as int?) ?? 0) / 100;

/// تصدير تقرير السوبر ماركت إلى Excel.
Future<void> exportReportExcel(BuildContext context, Map<String, dynamic> r, String label) async {
  try {
    final sales = r['sales'] as Map<String, dynamic>;
    final expenses = r['expenses'] as Map<String, dynamic>;
    final receivables = r['receivables'] as Map<String, dynamic>;
    final payables = r['payables'] as Map<String, dynamic>;
    final stock = r['stock'] as Map<String, dynamic>;
    final net = (sales['profitCents'] as int) - (expenses['totalCents'] as int);
    final w = XlsxWriter()
      ..addSheet('الملخص', [
        ['البند', 'القيمة'],
        ['الفترة', label],
        ['صافي ربح المبيعات بعد المصروفات', _p(net)],
        ['إيرادات المبيعات', _p(sales['revenueCents'])],
        ['تكلفة البضاعة المباعة', _p(sales['costCents'])],
        ['ربح المبيعات', _p(sales['profitCents'])],
        ['الخصومات', _p(sales['discountCents'])],
        ['المرتجعات', _p(sales['returnsCents'])],
        ['المصروفات', _p(expenses['totalCents'])],
        ['قيمة المخزون', _p(stock['valueCents'])],
        ['مستحقات العملاء', _p(receivables['totalCents'])],
        ['مستحقات الموردين', _p(payables['totalCents'])],
      ])
      ..addSheet('المبيعات اليومية', [
        ['التاريخ', 'المبيعات', 'المصروفات'],
        for (final day in (r['daily'] as List).cast<Map<String, dynamic>>()) [day['date'], _p(day['sales']), _p(day['expenses'])],
      ])
      ..addSheet('الأصناف الأكثر مبيعاً', [
        ['الصنف', 'الكمية', 'المبيعات', 'الربح'],
        for (final item in (sales['topProducts'] as List).cast<Map<String, dynamic>>()) [item['name'], item['qty'], _p(item['revenue']), _p(item['profit'])],
      ])
      ..addSheet('المصروفات', [
        ['البند', 'المبلغ'],
        for (final item in (expenses['byCategory'] as List).cast<Map<String, dynamic>>()) [item['name'], _p(item['total'])],
      ])
      ..addSheet('أرصدة العملاء', [
        ['العميل', 'رقم الهاتف', 'الرصيد المستحق'],
        for (final item in (receivables['customers'] as List).cast<Map<String, dynamic>>()) [item['name'], item['phone'], _p(item['balanceCents'])],
      ])
      ..addSheet('أرصدة الموردين', [
        ['المورد', 'الرصيد المستحق'],
        for (final item in (payables['suppliers'] as List).cast<Map<String, dynamic>>()) [item['name'], _p(item['balanceCents'])],
      ])
      ..addSheet('المخزون الراكد', [
        ['الصنف', 'الكمية', 'قيمة المخزون'],
        for (final item in (stock['deadStock'] as List).cast<Map<String, dynamic>>()) [item['name'], item['qty'], _p(item['value'])],
      ])
      ..addSheet('أصناف منخفضة المخزون', [
        ['الصنف', 'الكمية الحالية', 'حد التنبيه'],
        for (final item in (stock['lowStock'] as List).cast<Map<String, dynamic>>()) [item['name'], item['qty'], item['low_stock']],
      ]);
    final path = await saveOrShareFile(
      w.build(),
      'تقرير NASR MARKET PRO - ${latinDigits(label).replaceAll(RegExp(r'[\\/:*?"<>|]'), '-')}.xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
    if (path != null && context.mounted) showMessage(context, 'تم حفظ التقرير في: $path');
  } catch (e) {
    if (context.mounted) showMessage(context, 'تعذّر تصدير التقرير: $e', error: true);
  }
}

/// تصدير تقرير السوبر ماركت إلى PDF.
Future<void> exportReportPdf(BuildContext context, WidgetRef ref, Map<String, dynamic> r, String label) async {
  try {
    final shop = await ref.read(shopProvider.future);
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold), title: 'تقرير $label');
    final sales = r['sales'] as Map<String, dynamic>;
    final expenses = r['expenses'] as Map<String, dynamic>;
    final receivables = r['receivables'] as Map<String, dynamic>;
    final payables = r['payables'] as Map<String, dynamic>;
    final stock = r['stock'] as Map<String, dynamic>;
    final net = (sales['profitCents'] as int) - (expenses['totalCents'] as int);

    pw.Widget table(String title, List<String> headers, List<List<String>> rows) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.SizedBox(height: 12),
        pw.Text(title, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        if (rows.isEmpty)
          pw.Text('—')
        else
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignment: pw.Alignment.centerRight,
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
          ),
      ],
    );

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      margin: const pw.EdgeInsets.all(28),
      header: (_) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text(shop.name, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.Text('تقرير: $label', style: const pw.TextStyle(fontSize: 11)),
      ]),
      footer: (c) => pw.Center(child: pw.Text('NASR MARKET PRO • ${formatDateTime(DateTime.now())} • صفحة ${c.pageNumber}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600))),
      build: (_) => [
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('صافي ربح المبيعات بعد المصروفات', style: const pw.TextStyle(fontSize: 10)),
            pw.Text(money(net), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          ]),
        ),
        table('الملخص', ['البند', 'القيمة'], [
          ['إيرادات المبيعات', money(sales['revenueCents'] as int)],
          ['عدد فواتير المبيعات', '${sales['count']}'],
          ['تكلفة البضاعة المباعة', money(sales['costCents'] as int)],
          ['ربح المبيعات', money(sales['profitCents'] as int)],
          ['الخصومات', money(sales['discountCents'] as int)],
          ['المرتجعات', money(sales['returnsCents'] as int)],
          ['المصروفات', money(expenses['totalCents'] as int)],
          ['قيمة المخزون', money(stock['valueCents'] as int)],
          ['مستحقات العملاء', money(receivables['totalCents'] as int)],
          ['مستحقات الموردين', money(payables['totalCents'] as int)],
        ]),
        table('الأصناف الأكثر مبيعاً', ['الصنف', 'الكمية', 'المبيعات', 'الربح'], [
          for (final item in (sales['topProducts'] as List).cast<Map<String, dynamic>>())
            [item['name'] as String, '${item['qty']}', money(item['revenue'] as int), money(item['profit'] as int)],
        ]),
        table('المصروفات حسب البند', ['البند', 'المبلغ'], [
          for (final item in (expenses['byCategory'] as List).cast<Map<String, dynamic>>()) [item['name'] as String, money(item['total'] as int)],
        ]),
        table('المبيعات اليومية', ['التاريخ', 'المبيعات', 'المصروفات'], [
          for (final day in (r['daily'] as List).cast<Map<String, dynamic>>())
            [formatDate(DateTime.parse(day['date'] as String)), money(day['sales'] as int? ?? 0), money(day['expenses'] as int? ?? 0)],
        ]),
        table('المبالغ المستحقة من العملاء', ['العميل', 'رقم الهاتف', 'الرصيد المستحق'], [
          for (final item in (receivables['customers'] as List).cast<Map<String, dynamic>>())
            [item['name'] as String, item['phone'] as String? ?? '', money(item['balanceCents'] as int)],
        ]),
        table('المبالغ المستحقة للموردين', ['المورد', 'الرصيد المستحق'], [
          for (final item in (payables['suppliers'] as List).cast<Map<String, dynamic>>())
            [item['name'] as String, money(item['balanceCents'] as int)],
        ]),
        table('المخزون الراكد', ['الصنف', 'الكمية', 'قيمة المخزون'], [
          for (final item in (stock['deadStock'] as List).cast<Map<String, dynamic>>())
            [item['name'] as String, '${item['qty']}', money(item['value'] as int)],
        ]),
        table('أصناف منخفضة المخزون', ['الصنف', 'الكمية الحالية', 'حد التنبيه'], [
          for (final item in (stock['lowStock'] as List).cast<Map<String, dynamic>>())
            [item['name'] as String, '${item['qty']}', '${item['low_stock']}'],
        ]),
      ],
    ));
    await Printing.layoutPdf(onLayout: (_) async => doc.save(), name: 'تقرير $label');
  } catch (e) {
    if (context.mounted) showMessage(context, 'تعذّر تصدير التقرير: $e', error: true);
  }
}
