import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/catalog.dart';
import '../../core/format.dart';
import '../../core/pos_models.dart';
import '../../core/shop.dart';

pw.ThemeData? _theme;

Future<pw.ThemeData> _loadTheme() async {
  if (_theme != null) return _theme!;
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
  );
  return _theme = pw.ThemeData.withFont(
    base: regular,
    bold: bold,
    fontFallback: [regular],
  );
}

PdfPageFormat paperFormat(String paper) => switch (paper) {
  '58mm' => const PdfPageFormat(
    58 * PdfPageFormat.mm,
    double.infinity,
    marginAll: 2 * PdfPageFormat.mm,
  ),
  'a5' => PdfPageFormat.a5.copyWith(
    marginLeft: 12 * PdfPageFormat.mm,
    marginRight: 12 * PdfPageFormat.mm,
    marginTop: 10 * PdfPageFormat.mm,
    marginBottom: 10 * PdfPageFormat.mm,
  ),
  'a4' => PdfPageFormat.a4.copyWith(
    marginLeft: 20 * PdfPageFormat.mm,
    marginRight: 20 * PdfPageFormat.mm,
    marginTop: 15 * PdfPageFormat.mm,
    marginBottom: 15 * PdfPageFormat.mm,
  ),
  _ => const PdfPageFormat(
    80 * PdfPageFormat.mm,
    double.infinity,
    marginAll: 3 * PdfPageFormat.mm,
  ),
};

bool _isRoll(String paper) => paper == '80mm' || paper == '58mm';

/// فاتورة بيع (أمين الصندوق).
Future<Uint8List> buildSalePdf(
  SaleDetail detail,
  ShopProfile shop, {
  String? paper,
}) async {
  final theme = await _loadTheme();
  final s = detail.sale;
  final size = paper ?? shop.receiptPaper;
  final small = size == '58mm';
  final scale = small
      ? 0.85
      : _isRoll(size)
      ? 1.0
      : 1.15;
  final logoBytes = shop.logo;
  final doc = pw.Document(
    theme: theme,
    title: 'فاتورة ${s.number}',
    author: shop.name,
  );

  pw.TextStyle st(double v, {bool bold = false}) => pw.TextStyle(
    fontSize: v * scale,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
  );
  pw.Widget divider() => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4),
    child: pw.Divider(
      thickness: 0.6,
      borderStyle: pw.BorderStyle.dashed,
      color: PdfColors.grey700,
    ),
  );
  pw.Widget total(String label, String value, {bool bold = false}) => pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(label, style: st(bold ? 11 : 9, bold: bold)),
      pw.Text(value, style: st(bold ? 12 : 9, bold: bold)),
    ],
  );

  final content = pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Center(
        child: logoBytes == null
            ? pw.Text('NASR MARKET PRO', style: st(12, bold: true))
            : pw.Image(pw.MemoryImage(logoBytes), height: 40 * scale, fit: pw.BoxFit.contain),
      ),
      pw.Center(
        child: pw.Text(
          shop.branding.effectiveDisplayName(shop.name),
          style: st(14, bold: true),
          textAlign: pw.TextAlign.center,
        ),
      ),
      if (shop.phone != null)
        pw.Center(
          child: pw.Text(
            shop.phone!,
            style: st(9),
            textDirection: pw.TextDirection.ltr,
          ),
        ),
      if (shop.address != null)
        pw.Center(
          child: pw.Text(
            shop.address!,
            style: st(8),
            textAlign: pw.TextAlign.center,
          ),
        ),
      divider(),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('فاتورة بيع', style: st(11, bold: true)),
          pw.Text(
            '#${s.number}',
            style: st(14, bold: true),
            textDirection: pw.TextDirection.ltr,
          ),
        ],
      ),
      pw.Text(formatDateTime(s.createdAt), style: st(8)),
      if (s.customerName != null)
        pw.Text('العميل: ${s.customerName}', style: st(9)),
      if (s.userName != null) pw.Text('أمين الصندوق: ${s.userName}', style: st(8)),
      divider(),
      for (final i in detail.items) ...[
        pw.Text(i.name, style: st(9, bold: true)),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('${i.qty} × ${money(i.unitPriceCents)}', style: st(8)),
            pw.Text(money(i.qty * i.unitPriceCents), style: st(9)),
          ],
        ),
        if (i.imei != null)
          pw.Text(
            'IMEI: ${i.imei}${i.condition == 'used' ? ' (مستعمل)' : ''}',
            style: st(8),
          ),
        if (i.warrantyMonths > 0)
          pw.Text(
            'ضمان ${i.warrantyMonths} شهر حتى ${formatDate(DateTime(s.createdAt.year, s.createdAt.month + i.warrantyMonths, s.createdAt.day))}',
            style: st(8, bold: true),
          ),
        if (i.returnedQty > 0) pw.Text('مرتجع: ${i.returnedQty}', style: st(7)),
        pw.SizedBox(height: 3),
      ],
      divider(),
      if (s.discountCents > 0) ...[
        total('الإجمالي', money(s.subtotalCents)),
        total('خصم', '- ${money(s.discountCents)}'),
      ],
      total('المطلوب', money(s.totalCents), bold: true),
      for (final p in detail.payments.where((p) => p.type == 'sale'))
        total('مدفوع (${p.method.label})', money(p.amountCents)),
      if (s.returnedCents > 0) total('مرتجع', money(s.returnedCents)),
      if (s.dueCents > 0) total('الباقي (آجل)', money(s.dueCents), bold: true),
      pw.SizedBox(height: 8),
      pw.Center(child: pw.Text('شكراً لزيارتكم', style: st(9, bold: true))),
      if (shop.branding.tagline.isNotEmpty)
        pw.Center(child: pw.Text(shop.branding.tagline, style: st(7), textAlign: pw.TextAlign.center)),
      pw.Center(child: pw.Text('الاستبدال والاسترجاع بالفاتورة', style: st(7))),
      if (shop.branding.receiptFooter.isNotEmpty) ...[
        pw.SizedBox(height: 4),
        pw.Center(child: pw.Text(shop.branding.receiptFooter, style: st(7), textAlign: pw.TextAlign.center)),
      ],
      pw.SizedBox(height: 4),
      pw.Center(child: pw.Text('NASR MARKET PRO', style: st(6).copyWith(color: PdfColors.grey600))),
    ],
  );

  doc.addPage(
    pw.Page(
      pageFormat: paperFormat(size),
      textDirection: pw.TextDirection.rtl,
      build: (_) => _isRoll(size)
          ? content
          : pw.Center(
              child: pw.SizedBox(width: 110 * PdfPageFormat.mm, child: content),
            ),
    ),
  );
  return doc.save();
}

/// ملصقات باركود للأصناف: ملصق بمقاس 50×30 مم لكل صنف (لطابعة الملصقات)، أو ورقة A4 تحتوي على عدة ملصقات.
Future<Uint8List> buildBarcodeLabelsPdf(
  List<({Product product, int copies})> items,
  ShopProfile shop, {
  bool a4 = false,
}) async {
  final theme = await _loadTheme();
  final doc = pw.Document(theme: theme, title: 'الرمز الشريطي');
  pw.Widget label(Product p) {
    final code = p.barcode!;
    final ean = code.length == 13 && RegExp(r'^\d+$').hasMatch(code);
    return pw.Container(
      width: 48 * PdfPageFormat.mm,
      padding: const pw.EdgeInsets.all(3),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text(
            shop.branding.effectiveDisplayName(shop.name),
            style: const pw.TextStyle(fontSize: 6),
            maxLines: 1,
          ),
          pw.Text(
            p.name,
            style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
            maxLines: 1,
          ),
          pw.SizedBox(height: 2),
          pw.BarcodeWidget(
            barcode: ean ? pw.Barcode.ean13() : pw.Barcode.code128(),
            data: code,
            height: 26,
            width: 120,
            textStyle: const pw.TextStyle(fontSize: 6),
          ),
          pw.Text(
            money(p.priceCents),
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
  }

  final labels = [
    for (final i in items.where((i) => i.product.barcode != null))
      for (var k = 0; k < i.copies; k++) label(i.product),
  ];
  if (a4) {
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.copyWith(
          marginLeft: 20,
          marginRight: 20,
          marginTop: 20,
          marginBottom: 20,
        ),
        textDirection: pw.TextDirection.rtl,
        build: (_) => [pw.Wrap(spacing: 6, runSpacing: 6, children: labels)],
      ),
    );
  } else {
    for (final l in labels) {
      doc.addPage(
        pw.Page(
          pageFormat: const PdfPageFormat(
            50 * PdfPageFormat.mm,
            30 * PdfPageFormat.mm,
            marginAll: 1 * PdfPageFormat.mm,
          ),
          textDirection: pw.TextDirection.rtl,
          build: (_) => pw.Center(child: l),
        ),
      );
    }
  }
  return doc.save();
}
