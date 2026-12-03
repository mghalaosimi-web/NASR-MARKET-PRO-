import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/format.dart';
import '../../core/pos_models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/ticket_status.dart';
import '../../widgets/barcode_scan.dart';
import '../../widgets/common.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ticket_widgets.dart';
import '../pos/providers.dart';

/// المشتريات والموردين.
class PurchasesScreen extends ConsumerWidget {
  const PurchasesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('المشتريات'),
          bottom: const TabBar(tabs: [Tab(text: 'فواتير الشراء'), Tab(text: 'الموردون')]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const NewPurchaseScreen())),
          icon: const Icon(Icons.add_rounded),
          label: const Text('فاتورة شراء'),
        ),
        body: const TabBarView(children: [_PurchasesList(), _SuppliersList()]),
      ),
    );
  }
}

class _PurchasesList extends ConsumerWidget {
  const _PurchasesList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(purchasesProvider);
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: ErrorBanner(errorText(e))),
      data: (list) => list.isEmpty
          ? const EmptyState(icon: Icons.local_shipping_outlined, message: 'لا توجد فواتير شراء حتى الآن.\nعند استلام البضاعة من المورد، سجّلها هنا لتُضاف الكميات تلقائياً إلى المخزون.')
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, i) {
                final p = list[i];
                return Card(
                  child: ListTile(
                    title: Text('#${p.number} • ${p.supplierName ?? 'دون مورد'}'),
                    subtitle: Text('${formatDateTime(p.createdAt)} • ${p.itemsCount} قطعة${p.userName != null ? ' • ${p.userName}' : ''}'),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(money(p.totalCents), style: const TextStyle().bold),
                      if (p.dueCents > 0) Text('باقي ${money(p.dueCents)}', style: const TextStyle(fontSize: 12, color: brandOrange)),
                    ]),
                  ),
                );
              },
            ),
    );
  }
}

class _SuppliersList extends ConsumerWidget {
  const _SuppliersList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(suppliersProvider);
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: ErrorBanner(errorText(e))),
      data: (list) => ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 96), children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: () => showDialog<void>(context: context, builder: (_) => const SupplierDialog()),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('مورد جديد'),
          ),
        ),
        const SizedBox(height: 8),
        for (final s in list)
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.local_shipping_rounded)),
              title: Text(s.name),
              subtitle: s.phone != null ? Text(s.phone!) : null,
              trailing: s.balanceCents > 0
                  ? Text('المستحق: ${money(s.balanceCents)}', style: const TextStyle(color: brandOrange).bold)
                  : const Text('مسدد بالكامل'),
              onTap: () => showDialog<void>(context: context, builder: (_) => _SupplierPayDialog(supplier: s)),
            ),
          ),
      ]),
    );
  }
}

class SupplierDialog extends ConsumerStatefulWidget {
  const SupplierDialog({super.key});

  @override
  ConsumerState<SupplierDialog> createState() => _SupplierDialogState();
}

class _SupplierDialogState extends ConsumerState<SupplierDialog> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      final res = await ref.read(sessionProvider).value!.api!.post('/api/suppliers', {'name': _name.text, 'phone': _phone.text});
      ref.invalidate(suppliersProvider);
      if (mounted) Navigator.pop(context, Supplier(res['supplier'] as Map<String, dynamic>));
    } catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('مورد جديد'),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _name, autofocus: true, decoration: const InputDecoration(labelText: 'اسم المورد')),
          const SizedBox(height: 12),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
          if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}

class _SupplierPayDialog extends ConsumerStatefulWidget {
  const _SupplierPayDialog({required this.supplier});
  final Supplier supplier;

  @override
  ConsumerState<_SupplierPayDialog> createState() => _SupplierPayDialogState();
}

class _SupplierPayDialogState extends ConsumerState<_SupplierPayDialog> {
  late final _amount = TextEditingController(text: widget.supplier.balanceCents > 0 ? moneyInput(widget.supplier.balanceCents) : '');
  PaymentMethod _method = PaymentMethod.cash;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider).value!.api!.post('/api/suppliers/${widget.supplier.id}/payments', {
        'amountCents': parseMoney(_amount.text),
        'method': _method.name,
      });
      ref.invalidate(suppliersProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.supplier;
    return AlertDialog(
      title: Text(s.name),
      content: SizedBox(
        width: 400,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.balanceCents > 0 ? 'المبلغ المستحق عليك: ${money(s.balanceCents)}' : 'الحساب مسدد بالكامل'),
          const SizedBox(height: 12),
          MoneyField(controller: _amount, label: 'دفعة للمورد', autofocus: true),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final m in PaymentMethod.values.where((m) => m != PaymentMethod.other))
              ChoiceChip(label: Text(m.label), selected: _method == m, onSelected: (_) => setState(() => _method = m)),
          ]),
          if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('قفل')),
        SizedBox(width: 120, child: BusyButton(label: 'دفع', busy: _busy, onPressed: _save)),
      ],
    );
  }
}

class _PurchaseLine {
  _PurchaseLine(this.product, {this.productUnit})
      : cost = productUnit == null
            ? product.costCents
            : ((product.costCents * productUnit.factorMilli + 500) ~/ 1000);
  final Product product;
  final ProductUnit? productUnit;
  int quantityMilli = 1000;
  int get qty => quantityMilli ~/ 1000;
  set qty(int value) => quantityMilli = value * 1000;
  int cost;
  String? batchNumber;
  String? manufactureDate;
  String? expiryDate;
  final imeis = <String>[];

  int get count => product.serialized ? imeis.length : qty;
  int get totalCents => product.serialized ? imeis.length * cost : (quantityMilli * cost / 1000).round();
}

/// فاتورة شراء جديدة: المورد، والأصناف مع الكميات وأسعار الشراء، والأجهزة مع أرقام IMEI.
class NewPurchaseScreen extends ConsumerStatefulWidget {
  const NewPurchaseScreen({super.key});

  @override
  ConsumerState<NewPurchaseScreen> createState() => _NewPurchaseScreenState();
}

class _NewPurchaseScreenState extends ConsumerState<NewPurchaseScreen> {
  Supplier? _supplier;
  final _lines = <_PurchaseLine>[];
  final _search = TextEditingController();
  final _paid = TextEditingController();
  bool _paidEdited = false;
  PaymentMethod _method = PaymentMethod.cash;
  List<Product> _results = [];
  Timer? _debounce;
  bool _busy = false;
  String? _error;
  String? _idempotencyKey;

  int get _total => _lines.fold(0, (s, l) => s + l.totalCents);

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _paid.dispose();
    super.dispose();
  }

  Future<void> _find(String v) async {
    if (v.trim().isEmpty) return setState(() => _results = []);
    final res = await ref.read(sessionProvider).value!.api!.get('/api/products', query: {'q': v.trim(), 'limit': '8'});
    if (mounted) setState(() => _results = (res['products'] as List).map((j) => Product(j as Map<String, dynamic>)).toList());
  }

  Future<void> _add(Product p) async {
    ProductUnit? productUnit;
    if (!p.serialized) {
      try {
        final response = await ref.read(sessionProvider).value!.api!.get('/api/products/${p.id}/units');
        final units = (response['units'] as List).map((j) => ProductUnit(j as Map<String, dynamic>)).toList();
        if (units.length == 1) {
          productUnit = units.single;
        } else if (units.length > 1) {
          productUnit = await showDialog<ProductUnit>(
            context: context,
            builder: (_) => _PurchaseUnitPickerDialog(product: p, units: units),
          );
          if (productUnit == null) return;
        }
      } catch (e) {
        if (mounted) showMessage(context, errorText(e), error: true);
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      if (!_lines.any((l) => l.product.id == p.id && l.productUnit?.id == productUnit?.id)) {
        _lines.add(_PurchaseLine(p, productUnit: productUnit));
      }
      _results = [];
      _search.clear();
      if (!_paidEdited) _paid.text = moneyInput(_total);
    });
  }

  Future<void> _save() async {
    if (_lines.isEmpty) return;
    final paid = _paidEdited ? (parseMoney(_paid.text) ?? 0) : _total;
    _idempotencyKey ??= const Uuid().v4();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider).value!.api!.post('/api/purchases', {
        'idempotencyKey': _idempotencyKey,
        'supplierId': _supplier?.id,
        'items': [
          for (final l in _lines)
            {
              'productId': l.product.id,
              'quantityMilli': l.quantityMilli,
              'productUnitId': ?l.productUnit?.id,
              'unitCostCents': l.cost,
              if (l.batchNumber?.trim().isNotEmpty == true) 'batchNumber': l.batchNumber!.trim(),
              if (l.manufactureDate?.trim().isNotEmpty == true) 'manufactureDate': l.manufactureDate!.trim(),
              if (l.expiryDate?.trim().isNotEmpty == true) 'expiryDate': l.expiryDate!.trim(),
              if (l.product.serialized) 'units': [for (final i in l.imeis) {'imei': i}],
            },
        ],
        'paidCents': paid,
        'method': _method.name,
      });
      _idempotencyKey = null;
      ref.invalidate(purchasesProvider);
      ref.invalidate(productsProvider);
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(context, 'تم تسجيل فاتورة الشراء وإضافة البضاعة إلى المخزون');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersProvider).value ?? const <Supplier>[];
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('فاتورة شراء جديدة')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        SectionCard(title: 'المورد', icon: Icons.local_shipping_rounded, children: [
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: _supplier?.id,
                decoration: const InputDecoration(labelText: 'اختر المورد'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('دون مورد (شراء نقدي)')),
                  for (final s in suppliers) DropdownMenuItem(value: s.id, child: Text(s.name)),
                ],
                onChanged: (v) => setState(() => _supplier = suppliers.where((s) => s.id == v).firstOrNull),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'مورد جديد',
              icon: const Icon(Icons.add_rounded),
              onPressed: () async {
                final s = await showDialog<Supplier>(context: context, builder: (_) => const SupplierDialog());
                if (s != null) setState(() => _supplier = s);
              },
            ),
          ]),
        ]),
        const SizedBox(height: 12),
        SectionCard(title: 'الأصناف', icon: Icons.inventory_2_rounded, children: [
          TextField(
            controller: _search,
            decoration: InputDecoration(
              hintText: 'امسح الرمز الشريطي أو أدخل اسم الصنف',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: cameraScanSupported
                  ? IconButton(
                      icon: const Icon(Icons.photo_camera_rounded),
                      onPressed: () async {
                        final c = await scanBarcode(context);
                        if (c != null) {
                          _search.text = c;
                          await _find(c);
                          if (_results.length == 1) _add(_results.first);
                        }
                      },
                    )
                  : null,
            ),
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), () => _find(v));
            },
            onSubmitted: (v) async {
              await _find(v);
              if (_results.length == 1) _add(_results.first);
            },
          ),
          for (final p in _results)
            ListTile(dense: true, title: Text(p.name), subtitle: Text(p.barcode ?? ''), trailing: const Icon(Icons.add_rounded), onTap: () => _add(p)),
          if (_results.isEmpty && _search.text.trim().isNotEmpty)
            const Padding(padding: EdgeInsets.all(8), child: Text('هل الصنف غير موجود؟ أضفه أولاً من شاشة المخزون.')),
          const SizedBox(height: 8),
          for (final l in _lines) _LineEditor(line: l, onChanged: () => setState(() {
            if (!_paidEdited) _paid.text = moneyInput(_total);
          }), onRemove: () => setState(() => _lines.remove(l))),
        ]),
        const SizedBox(height: 12),
        SectionCard(title: 'الحساب', icon: Icons.payments_rounded, children: [
          Row(children: [Expanded(child: Text('الإجمالي', style: text.titleMedium)), Text(money(_total), style: text.titleLarge?.bold)]),
          const SizedBox(height: 12),
          MoneyField(controller: _paid, label: 'المبلغ المدفوع للمورد الآن', onChanged: (_) => setState(() => _paidEdited = true)),
          if (_paidEdited && (parseMoney(_paid.text) ?? 0) < _total)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('المبلغ المتبقي للمورد: ${money(_total - (parseMoney(_paid.text) ?? 0))}', style: const TextStyle(color: brandOrange).semiBold),
            ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final m in PaymentMethod.values.where((m) => m != PaymentMethod.other))
              ChoiceChip(label: Text(m.label), selected: _method == m, onSelected: (_) => setState(() => _method = m)),
          ]),
        ]),
        if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
        const SizedBox(height: 16),
        BusyButton(label: 'حفظ فاتورة الشراء', icon: Icons.check_rounded, busy: _busy, onPressed: _lines.isEmpty ? null : _save),
      ]),
    );
  }
}

class _PurchaseUnitPickerDialog extends StatelessWidget {
  const _PurchaseUnitPickerDialog({required this.product, required this.units});
  final Product product;
  final List<ProductUnit> units;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('اختر وحدة الشراء • ${product.name}'),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final unit in units)
                ListTile(
                  title: Text(unit.name),
                  subtitle: Text('كل وحدة = ${unit.factorMilli / 1000} من وحدة الأساس'),
                  onTap: () => Navigator.pop(context, unit),
                ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء'))],
      );
}

int? _parsePurchaseQuantityMilli(String raw) {
  final value = latinDigits(raw.trim()).replaceAll(',', '.');
  final parts = value.split('.');
  bool digitsOnly(String text) => text.isNotEmpty && text.codeUnits.every((code) => code >= 48 && code <= 57);
  if (parts.length > 2 || !digitsOnly(parts.first)) return null;
  if (parts.length == 2 && (parts[1].length > 3 || !digitsOnly(parts[1]))) return null;
  final whole = int.tryParse(parts.first);
  if (whole == null) return null;
  return whole * 1000 + (parts.length == 1 ? 0 : int.parse(parts[1].padRight(3, '0')));
}

String _formatPurchaseQuantityMilli(int milli) {
  final whole = milli ~/ 1000;
  var fraction = (milli % 1000).toString().padLeft(3, '0');
  while (fraction.endsWith('0')) { fraction = fraction.substring(0, fraction.length - 1); }
  return fraction.isEmpty ? whole.toString() : whole.toString() + '.' + fraction;
}

class _LineEditor extends StatefulWidget {
  const _LineEditor({required this.line, required this.onChanged, required this.onRemove});
  final _PurchaseLine line;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  State<_LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends State<_LineEditor> {
  late final _cost = TextEditingController(text: moneyInput(widget.line.cost));
  late final _qty = TextEditingController(text: _formatPurchaseQuantityMilli(widget.line.quantityMilli));
  final _imei = TextEditingController();
  late final _batch = TextEditingController(text: widget.line.batchNumber);
  late final _manufacture = TextEditingController(text: widget.line.manufactureDate);
  late final _expiry = TextEditingController(text: widget.line.expiryDate);

  @override
  void dispose() {
    _cost.dispose();
    _qty.dispose();
    _imei.dispose();
    _batch.dispose();
    _manufacture.dispose();
    _expiry.dispose();
    super.dispose();
  }

  void _addImei(String v) {
    final x = latinDigits(v.trim());
    if (x.length < 8 || widget.line.imeis.contains(x)) return;
    widget.line.imeis.add(x);
    _imei.clear();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.line;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(l.product.name + (l.productUnit == null ? '' : ' • ${l.productUnit!.name}'), style: const TextStyle().semiBold)),
            IconButton(icon: const Icon(Icons.close_rounded), onPressed: widget.onRemove),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!l.product.serialized) ...[
              SizedBox(
                width: 100,
                child: TextField(
                  controller: _qty,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'الكمية'),
                  onChanged: (v) {
                    l.quantityMilli = _parsePurchaseQuantityMilli(v) ?? 0;
                    widget.onChanged();
                  },
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: MoneyField(
                controller: _cost,
                label: l.productUnit == null ? 'سعر شراء وحدة الأساس' : 'سعر شراء ${l.productUnit!.name}',
                onChanged: (v) {
                  l.cost = parseMoney(v) ?? 0;
                  widget.onChanged();
                },
              ),
            ),
          ]),
          if (!l.product.serialized) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _batch,
              decoration: const InputDecoration(labelText: 'رقم التشغيلة (اختياري)'),
              onChanged: (v) => l.batchNumber = v,
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _manufacture,
                  decoration: const InputDecoration(labelText: 'تاريخ الإنتاج YYYY-MM-DD'),
                  onChanged: (v) => l.manufactureDate = v,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _expiry,
                  decoration: const InputDecoration(labelText: 'تاريخ الانتهاء YYYY-MM-DD'),
                  onChanged: (v) => l.expiryDate = v,
                ),
              ),
            ]),
          ],
          if (l.product.serialized) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _imei,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'امسح IMEI كل جهاز (${l.imeis.length})',
                suffixIcon: cameraScanSupported
                    ? IconButton(
                        icon: const Icon(Icons.photo_camera_rounded),
                        onPressed: () async {
                          final c = await scanBarcode(context);
                          if (c != null) _addImei(c);
                        },
                      )
                    : null,
              ),
              onSubmitted: _addImei,
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final i in l.imeis)
                InputChip(
                  label: Text(i),
                  onDeleted: () {
                    l.imeis.remove(i);
                    widget.onChanged();
                  },
                ),
            ]),
          ],
          Align(alignment: AlignmentDirectional.centerEnd, child: Text('الإجمالي: ${money(l.totalCents)}')),
        ]),
      ),
    );
  }
}
