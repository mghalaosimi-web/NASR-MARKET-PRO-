import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/pos_models.dart';
import '../../core/product_sections.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/barcode_scan.dart';
import '../../widgets/common.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/suggest_field.dart';
import '../../widgets/ticket_widgets.dart';
import '../pos/providers.dart';
import '../receipts/print_service.dart';
import '../phones/phones_screen.dart' show captureAndUploadPhoto;
import 'import_screen.dart';


const _productTemplates = <({String label, String category, int cost, int price, bool serialized, int warranty})>[
  (label: 'مياه شرب 600 مل', category: 'مشروبات', cost: 100, price: 150, serialized: false, warranty: 0),
  (label: 'حليب كامل الدسم 1 لتر', category: 'ألبان وأجبان', cost: 450, price: 550, serialized: false, warranty: 0),
  (label: 'أرز 5 كجم', category: 'مواد غذائية', cost: 2800, price: 3300, serialized: false, warranty: 0),
  (label: 'سكر 1 كجم', category: 'مواد غذائية', cost: 450, price: 550, serialized: false, warranty: 0),
  (label: 'زيت طبخ 1.5 لتر', category: 'مواد غذائية', cost: 1100, price: 1350, serialized: false, warranty: 0),
  (label: 'دقيق أبيض 1 كجم', category: 'مواد غذائية', cost: 350, price: 450, serialized: false, warranty: 0),
  (label: 'عصير فواكه 1 لتر', category: 'مشروبات', cost: 500, price: 650, serialized: false, warranty: 0),
  (label: 'بسكويت شوكولاتة', category: 'تسالي وحلويات', cost: 120, price: 180, serialized: false, warranty: 0),
  (label: 'منظف متعدد الاستخدامات', category: 'منظفات', cost: 650, price: 850, serialized: false, warranty: 0),
  (label: 'مناديل ورقية', category: 'مستلزمات منزلية', cost: 250, price: 350, serialized: false, warranty: 0),
];
const _demoProducts = <({String name, String category, int cost, int price, int qty, bool serialized, int warranty})>[
  (name: 'عينة تجريبية — مياه شرب 600 مل', category: 'مشروبات', cost: 100, price: 150, qty: 48, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — حليب كامل الدسم 1 لتر', category: 'ألبان وأجبان', cost: 450, price: 550, qty: 18, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — أرز 5 كجم', category: 'مواد غذائية', cost: 2800, price: 3300, qty: 12, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — سكر 1 كجم', category: 'مواد غذائية', cost: 450, price: 550, qty: 25, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — زيت طبخ 1.5 لتر', category: 'مواد غذائية', cost: 1100, price: 1350, qty: 14, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — دقيق أبيض 1 كجم', category: 'مواد غذائية', cost: 350, price: 450, qty: 20, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — عصير فواكه 1 لتر', category: 'مشروبات', cost: 500, price: 650, qty: 16, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — بسكويت شوكولاتة', category: 'تسالي وحلويات', cost: 120, price: 180, qty: 36, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — منظف متعدد الاستخدامات', category: 'منظفات', cost: 650, price: 850, qty: 10, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — مناديل ورقية', category: 'مستلزمات منزلية', cost: 250, price: 350, qty: 30, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — مشروب غازي 330 مل', category: 'مشروبات', cost: 180, price: 250, qty: 48, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — مياه شرب 1.5 لتر', category: 'مشروبات', cost: 180, price: 250, qty: 36, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — عصير عبوة 250 مل', category: 'مشروبات', cost: 120, price: 180, qty: 60, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — تونة معلبة', category: 'مواد غذائية', cost: 550, price: 700, qty: 24, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — فاصوليا معلبة', category: 'مواد غذائية', cost: 300, price: 400, qty: 24, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — معجون طماطم 135 جم', category: 'مواد غذائية', cost: 100, price: 150, qty: 48, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — مكرونة 400 جم', category: 'مواد غذائية', cost: 250, price: 350, qty: 30, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — عدس 1 كجم', category: 'مواد غذائية', cost: 650, price: 800, qty: 18, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — شاي 250 جم', category: 'مشروبات', cost: 900, price: 1100, qty: 12, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — قهوة 200 جم', category: 'مشروبات', cost: 1200, price: 1450, qty: 10, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — تمر 500 جم', category: 'مواد غذائية', cost: 700, price: 900, qty: 16, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — رقائق بطاطس', category: 'تسالي وحلويات', cost: 150, price: 220, qty: 40, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — بسكويت سادة', category: 'تسالي وحلويات', cost: 100, price: 150, qty: 48, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — صابون يدين', category: 'منظفات', cost: 250, price: 350, qty: 24, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — سائل غسل الصحون', category: 'منظفات', cost: 500, price: 650, qty: 12, serialized: false, warranty: 0),
  (name: 'عينة تجريبية — مناديل مطبخ رول', category: 'مستلزمات منزلية', cost: 300, price: 400, qty: 20, serialized: false, warranty: 0),
];
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key, this.accessories = false});

  final bool accessories;

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _search = TextEditingController();
  String _query = '';
  String? _category;
  bool _lowOnly = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _addDemoProducts() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إضافة أصناف تجريبية'),
        content: const Text('ستُضاف عينة موسعة من المشروبات والمواد الغذائية المعلبة والجافة والتسالي والألبان والمنظفات ومستلزمات المنزل بكميات وأسعار افتراضية. ستظهر باسم «عينة تجريبية»، ويمكنك تعديلها أو إيقافها لاحقاً.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إضافة العينات')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    var added = 0;
    final api = ref.read(sessionProvider).value!.api!;
    try {
      final existing = await api.get('/api/products', query: {'q': 'عينة تجريبية', 'limit': '500'});
      final existingNames = ((existing['products'] as List?) ?? const [])
          .map((item) => (item as Map)['name'] as String)
          .toSet();
      for (final item in _demoProducts) {
        if (existingNames.contains(item.name)) continue;
        await api.post('/api/products', {
          'name': item.name, 'category': item.category, 'costCents': item.cost,
          'priceCents': item.price, 'qty': item.qty, 'lowStock': 1,
          'trackStock': true, 'serialized': item.serialized, 'warrantyMonths': item.warranty,
          'notes': 'بيانات تجريبية — يمكن تعديلها أو إيقاف الصنف.',
        });
        added++;
      }
      ref.invalidate(productsProvider);
      ref.invalidate(categoriesProvider);
      if (mounted) showMessage(context, 'تمت إضافة $added صنف تجريبي. الكتالوج يحتوي على ${_demoProducts.length} صنفاً؛ ابحث عن «عينة تجريبية» لإدارتها.');
    } catch (e) {
      ref.invalidate(productsProvider);
      ref.invalidate(categoriesProvider);
      if (mounted) showMessage(context, 'تمت إضافة $added من ${_demoProducts.length}؛ تعذرت متابعة البقية: ${errorText(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).value!.user!;
    final data = ref.watch(productsProvider((q: _query, category: _category, low: _lowOnly, section: widget.accessories ? 'accessories' : 'general')));
    final allCategories = ref.watch(categoriesProvider).value ?? const <String>[];
    final categories = allCategories
        .where((c) => widget.accessories ? isAccessoriesCategory(c) : !isAccessoriesCategory(c))
        .map((c) => widget.accessories ? visibleProductCategory(c) : c)
        .toList();
    final scheme = Theme.of(context).colorScheme;
    final r = data.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.accessories ? 'الأكسسوارات' : 'المخزون'),
        actions: [
          if (user.isOwner && !widget.accessories)
            TextButton.icon(
              onPressed: _addDemoProducts,
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('إضافة أصناف تجريبية'),
            ),
          if (user.isOwner && !widget.accessories)
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ImportScreen())),
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('استيراد من Excel'),
            ),
          IconButton(
            tooltip: 'طباعة رمز شريطي',
            icon: const Icon(Icons.qr_code_2_rounded),
            onPressed: r == null || r.items.isEmpty
                ? null
                : () => showDialog<void>(
                    context: context,
                    builder: (_) => _LabelsDialog(products: r.items.where((p) => p.barcode != null).toList()),
                  ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showDialog<void>(context: context, builder: (_) => ProductDialog(accessories: widget.accessories)),
        icon: const Icon(Icons.add_rounded),
        label: Text(widget.accessories ? 'إضافة ملحق' : 'صنف جديد'),
      ),
      body: Column(
        children: [
          if (r != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  Text('${r.count} صنف', style: const TextStyle().semiBold),
                  if (r.lowCount > 0)
                    InkWell(
                      onTap: () => setState(() => _lowOnly = !_lowOnly),
                      child: Text('${r.lowCount} أوشك على النفاد', style: TextStyle(color: scheme.error).semiBold),
                    ),
                  if (r.stockValueCents != null) Text('قيمة المخزون (بسعر الشراء): ${money(r.stockValueCents!)}'),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو الرمز الشريطي',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: cameraScanSupported
                    ? IconButton(
                        icon: const Icon(Icons.photo_camera_rounded),
                        onPressed: () async {
                          final code = await scanBarcode(context);
                          if (code != null) {
                            _search.text = code;
                            setState(() => _query = code);
                          }
                        },
                      )
                    : null,
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), () => setState(() => _query = v.trim()));
              },
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: FilterChip(label: const Text('أوشك على النفاد'), selected: _lowOnly, onSelected: (v) => setState(() => _lowOnly = v)),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: const Text('كل الأقسام'),
                    selected: _category == null,
                    onSelected: (_) => setState(() => _category = null),
                  ),
                ),
                for (final c in categories)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(label: Text(c), selected: (widget.accessories ? visibleProductCategory(_category) : _category) == c, onSelected: (_) => setState(() => _category = widget.accessories ? storedAccessoriesCategory(c) : c)),
                  ),
              ],
            ),
          ),
          Expanded(
            child: data.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Padding(padding: const EdgeInsets.all(20), child: ErrorBanner(errorText(e))),
              ),
              data: (r) => r.items.isEmpty
                  ? EmptyState(
                      icon: Icons.inventory_2_outlined,
                      message: _query.isEmpty && _category == null && !_lowOnly
                          ? (widget.accessories ? 'لا توجد أكسسوارات حتى الآن.\nابدأ بإضافة أول ملحق وتحديد تصنيفه.' : 'لا توجد أصناف حتى الآن.\nأضف صنفاً جديداً، أو استورد الأصناف من ملف Excel من برنامجك السابق.')
                          : 'لا توجد أصناف هنا',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                      itemCount: r.items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, i) => _ProductRow(product: r.items[i], showCost: user.isOwner, accessories: widget.accessories),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow({required this.product, required this.showCost, required this.accessories});
  final Product product;
  final bool showCost;
  final bool accessories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        title: Text(p.name, style: const TextStyle().semiBold),
        subtitle: Text([if ((p.category ?? '').isNotEmpty) visibleProductCategory(p.category), if (p.barcode != null) p.barcode!, if (showCost) 'سعر الشراء ${money(p.costCents)}'].join(' • ')),
        leading: p.imageFileId != null
            ? _ProductImageThumbnail(fileId: p.imageFileId!, size: 52)
            : p.trackStock && !p.serialized
                ? IconButton.filledTonal(
                    tooltip: 'إضافة كمية واردة',
                    icon: const Icon(Icons.add_rounded),
                    onPressed: () => showDialog<void>(context: context, builder: (_) => AddStockDialog(product: p)),
                  )
                : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'وحدات التعبئة والباركود',
              icon: const Icon(Icons.straighten_rounded),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => ProductUnitsDialog(product: p),
              ),
            ),
            if (p.trackStock && !p.serialized)
              IconButton(
                tooltip: 'الدفعات والصلاحية',
                icon: const Icon(Icons.event_available_outlined),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ProductBatchesDialog(product: p),
                ),
              ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(money(p.priceCents), style: TextStyle(color: scheme.primary).bold),
                if (p.trackStock)
                  Text(
                    p.outOfStock ? 'نفدت الكمية' : 'متاح ${p.formattedQty}',
                    style: TextStyle(fontSize: 12, color: p.isLow ? scheme.error : scheme.onSurfaceVariant).semiBold,
                  ),
              ],
            ),
          ],
        ),
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => ProductDialog(product: p, accessories: accessories),
        ),
      ),
    );
  }
}


class ProductUnitsDialog extends ConsumerStatefulWidget {
  const ProductUnitsDialog({super.key, required this.product});
  final Product product;

  @override
  ConsumerState<ProductUnitsDialog> createState() => _ProductUnitsDialogState();
}

class _ProductUnitsDialogState extends ConsumerState<ProductUnitsDialog> {
  late Future<List<ProductUnit>> _future;
  bool _busy = false;

  Future<List<ProductUnit>> _load() async {
    final api = ref.read(sessionProvider).value!.api!;
    final response = await api.get('/api/products/${widget.product.id}/units');
    return (response['units'] as List).map((row) => ProductUnit(row as Map<String, dynamic>)).toList();
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  void _refresh() => setState(() => _future = _load());

  Future<void> _addUnit(List<ProductUnit> existing) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _AddProductUnitDialog(isFirst: existing.isEmpty),
    );
    if (result == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider).value!.api!.post('/api/products/${widget.product.id}/units', result);
      if (mounted) _refresh();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('وحدات التعبئة • ${widget.product.name}'),
        content: SizedBox(
          width: 440,
          child: FutureBuilder<List<ProductUnit>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError) return ErrorBanner(errorText(snapshot.error!));
              final units = snapshot.data ?? const <ProductUnit>[];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (units.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('لم تُعرّف وحدة أساس لهذا الصنف بعد. ابدأ بوحدة الأساس ثم أضف مستويات التعبئة.'),
                    ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final unit in units)
                          ListTile(
                            leading: Icon(unit.isBase ? Icons.inventory_2_outlined : Icons.all_inbox_outlined),
                            title: Text(unit.name),
                            subtitle: Text(
                              '${unit.isBase ? 'وحدة أساس' : 'كل وحدة = ${unit.factorMilli / 1000} من الأساس'} • ${unit.dimension}'
                              '${unit.barcode == null ? '' : ' • ${unit.barcode}'}',
                            ),
                            trailing: unit.priceCents == null ? null : Text(money(unit.priceCents!)),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
          FilledButton.icon(
            onPressed: _busy ? null : () async {
              final units = await _future;
              await _addUnit(units);
            },
            icon: const Icon(Icons.add),
            label: Text(_busy ? 'جارٍ الحفظ…' : 'إضافة وحدة'),
          ),
        ],
      );
}

class _AddProductUnitDialog extends StatefulWidget {
  const _AddProductUnitDialog({required this.isFirst});
  final bool isFirst;

  @override
  State<_AddProductUnitDialog> createState() => _AddProductUnitDialogState();
}

class _AddProductUnitDialogState extends State<_AddProductUnitDialog> {
  final _name = TextEditingController();
  final _factor = TextEditingController(text: '1');
  final _barcode = TextEditingController();
  final _price = TextEditingController();
  String _dimension = 'count';

  @override
  void dispose() {
    _name.dispose();
    _factor.dispose();
    _barcode.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.isFirst ? 'تعريف وحدة الأساس' : 'إضافة مستوى تعبئة'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم الوحدة')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _dimension,
                decoration: const InputDecoration(labelText: 'بُعد الوحدة'),
                items: const [
                  DropdownMenuItem(value: 'count', child: Text('عدد')),
                  DropdownMenuItem(value: 'mass', child: Text('كتلة')),
                  DropdownMenuItem(value: 'volume', child: Text('حجم')),
                  DropdownMenuItem(value: 'length', child: Text('طول')),
                ],
                onChanged: (value) => setState(() => _dimension = value ?? 'count'),
              ),
              if (!widget.isFirst) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _factor,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'معامل التحويل × 1000 (مثال 24000 = 24 حبة)'),
                ),
              ],
              const SizedBox(height: 8),
              TextField(controller: _barcode, decoration: const InputDecoration(labelText: 'باركود الوحدة (اختياري)')),
              const SizedBox(height: 8),
              TextField(controller: _price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سعر البيع لهذه الوحدة (هللات) اختياري')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final name = _name.text.trim();
              final factor = widget.isFirst ? 1000 : int.tryParse(latinDigits(_factor.text));
              final price = _price.text.trim().isEmpty ? null : int.tryParse(latinDigits(_price.text));
              if (name.isEmpty || factor == null || factor <= 0 || (_price.text.trim().isNotEmpty && (price == null || price < 0))) {
                showMessage(context, 'تحقق من اسم الوحدة ومعامل التحويل والسعر', error: true);
                return;
              }
              Navigator.pop(context, {
                'name': name,
                'dimension': _dimension,
                'isBase': widget.isFirst,
                'factorMilli': factor,
                if (_barcode.text.trim().isNotEmpty) 'barcode': _barcode.text.trim(),
                if (price != null) 'priceCents': price,
              });
            },
            child: const Text('حفظ الوحدة'),
          ),
        ],
      );
}

class ProductBatchesDialog extends ConsumerStatefulWidget {
  const ProductBatchesDialog({super.key, required this.product});
  final Product product;

  @override
  ConsumerState<ProductBatchesDialog> createState() => _ProductBatchesDialogState();
}

class _ProductBatchesDialogState extends ConsumerState<ProductBatchesDialog> {
  late Future<List<Map<String, dynamic>>> _future;
  bool _busy = false;

  Future<List<Map<String, dynamic>>> _load() async {
    final api = ref.read(sessionProvider).value!.api!;
    final response = await api.get('/api/products/${widget.product.id}/batches');
    return (response['batches'] as List).cast<Map<String, dynamic>>();
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  void _refresh() => setState(() => _future = _load());

  Future<void> _receive() async {
    final data = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _BatchReceiptDialog());
    if (data == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider).value!.api!.post('/api/products/${widget.product.id}/batches', data);
      if (mounted) _refresh();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeStatus(Map<String, dynamic> batch, String status) async {
    try {
      await ref.read(sessionProvider).value!.api!.post(
        '/api/products/${widget.product.id}/batches/${batch['id']}/status',
        {'status': status},
      );
      if (mounted) _refresh();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  Future<void> _dispose(Map<String, dynamic> batch) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _BatchDisposeDialog(batch: batch),
    );
    if (data == null) return;
    try {
      await ref.read(sessionProvider).value!.api!.post(
        '/api/products/${widget.product.id}/batches/${batch['id']}/dispose',
        data,
      );
      if (mounted) _refresh();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('الدفعات والصلاحية • ${widget.product.name}'),
        content: SizedBox(
          width: 520,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError) return ErrorBanner(errorText(snapshot.error!));
              final batches = snapshot.data ?? const <Map<String, dynamic>>[];
              if (batches.isEmpty) return const Text('لا توجد دفعات مسجلة لهذا الصنف.');
              return ListView(
                shrinkWrap: true,
                children: [
                  for (final batch in batches)
                    Card(
                      child: ListTile(
                        title: Text(batch['batchNumber'] as String),
                        subtitle: Text(
                          'المتاح: ${_formatInventoryMilli(batch['qtyMilli'] as int)} • انتهاء: ${batch['expiryDate'] ?? 'غير محدد'} • ${batch['status']}',
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'quarantined' || value == 'active') {
                              _changeStatus(batch, value);
                            } else if (value == 'dispose') {
                              _dispose(batch);
                            }
                          },
                          itemBuilder: (_) => [
                            if (batch['status'] == 'active') const PopupMenuItem(value: 'quarantined', child: Text('عزل الدفعة')),
                            if (batch['status'] == 'quarantined') const PopupMenuItem(value: 'active', child: Text('إعادة التفعيل')),
                            if (batch['status'] == 'active' || batch['status'] == 'quarantined')
                              const PopupMenuItem(value: 'dispose', child: Text('إتلاف / فاقد')),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
          FilledButton.icon(onPressed: _busy ? null : _receive, icon: const Icon(Icons.add), label: const Text('استلام دفعة')),
        ],
      );
}

String _formatInventoryMilli(int milli) {
  final whole = milli ~/ 1000;
  var fraction = (milli % 1000).toString().padLeft(3, '0');
  while (fraction.endsWith('0')) { fraction = fraction.substring(0, fraction.length - 1); }
  return fraction.isEmpty ? whole.toString() : whole.toString() + '.' + fraction;
}

class _BatchReceiptDialog extends StatefulWidget {
  const _BatchReceiptDialog();

  @override
  State<_BatchReceiptDialog> createState() => _BatchReceiptDialogState();
}

class _BatchReceiptDialogState extends State<_BatchReceiptDialog> {
  final _number = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _cost = TextEditingController(text: '0');
  final _manufacture = TextEditingController();
  final _expiry = TextEditingController();

  @override
  void dispose() {
    _number.dispose();
    _quantity.dispose();
    _cost.dispose();
    _manufacture.dispose();
    _expiry.dispose();
    super.dispose();
  }

  int? _milli(String raw) {
    final parts = latinDigits(raw.trim()).replaceAll(',', '.').split('.');
    bool digits(String s) => s.isNotEmpty && s.codeUnits.every((c) => c >= 48 && c <= 57);
    if (parts.length > 2 || !digits(parts.first) || (parts.length == 2 && (parts[1].length > 3 || !digits(parts[1])))) return null;
    final whole = int.tryParse(parts.first);
    if (whole == null) return null;
    return whole * 1000 + (parts.length == 1 ? 0 : int.parse(parts[1].padRight(3, '0')));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('استلام دفعة جديدة'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _number, decoration: const InputDecoration(labelText: 'رقم التشغيلة')),
              TextField(controller: _quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية بوحدة الأساس')),
              TextField(controller: _cost, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'تكلفة وحدة الأساس (هللات)')),
              TextField(controller: _manufacture, decoration: const InputDecoration(labelText: 'تاريخ الإنتاج YYYY-MM-DD')),
              TextField(controller: _expiry, decoration: const InputDecoration(labelText: 'تاريخ الانتهاء YYYY-MM-DD')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final qty = _milli(_quantity.text);
              final cost = int.tryParse(latinDigits(_cost.text));
              if (_number.text.trim().isEmpty || qty == null || qty <= 0 || cost == null || cost < 0) {
                showMessage(context, 'تحقق من رقم التشغيلة والكمية والتكلفة', error: true);
                return;
              }
              Navigator.pop(context, {
                'batchNumber': _number.text.trim(),
                'quantityMilli': qty,
                'costCents': cost,
                if (_manufacture.text.trim().isNotEmpty) 'manufactureDate': _manufacture.text.trim(),
                if (_expiry.text.trim().isNotEmpty) 'expiryDate': _expiry.text.trim(),
              });
            },
            child: const Text('استلام'),
          ),
        ],
      );
}

class _BatchDisposeDialog extends StatefulWidget {
  const _BatchDisposeDialog({required this.batch});
  final Map<String, dynamic> batch;

  @override
  State<_BatchDisposeDialog> createState() => _BatchDisposeDialogState();
}

class _BatchDisposeDialogState extends State<_BatchDisposeDialog> {
  final _quantity = TextEditingController(text: '1');
  String _reason = 'damage';

  @override
  void dispose() { _quantity.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('تسوية الدفعة ${widget.batch['batchNumber']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'الكمية بوحدة الأساس')),
            DropdownButtonFormField<String>(
              value: _reason,
              items: const [
                DropdownMenuItem(value: 'damage', child: Text('تالف')),
                DropdownMenuItem(value: 'loss', child: Text('فاقد')),
                DropdownMenuItem(value: 'expiry', child: Text('منتهي الصلاحية')),
              ],
              onChanged: (v) => setState(() => _reason = v ?? 'damage'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final raw = latinDigits(_quantity.text.trim()).replaceAll(',', '.').split('.');
              bool digits(String s) => s.isNotEmpty && s.codeUnits.every((c) => c >= 48 && c <= 57);
              if (raw.length > 2 || !digits(raw.first) || (raw.length == 2 && (raw[1].length > 3 || !digits(raw[1])))) {
                showMessage(context, 'الكمية غير صحيحة', error: true);
                return;
              }
              final qty = int.parse(raw.first) * 1000 + (raw.length == 1 ? 0 : int.parse(raw[1].padRight(3, '0')));
              if (qty <= 0) { showMessage(context, 'أدخل كمية صحيحة', error: true); return; }
              Navigator.pop(context, {'quantityMilli': qty, 'reason': _reason});
            },
            child: const Text('تأكيد التسوية'),
          ),
        ],
      );
}

class _ProductImageThumbnail extends ConsumerWidget {
  const _ProductImageThumbnail({required this.fileId, this.size = 64});
  final String fileId;
  final double size;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(sessionProvider).value!.api!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        '${api.baseUrl}/api/files/$fileId', width: size, height: size, fit: BoxFit.cover,
        headers: {'authorization': 'Bearer ${api.token}'},
        errorBuilder: (_, _, _) => Container(width: size, height: size,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: const Icon(Icons.broken_image_outlined)),
      ),
    );
  }
}

class ProductDialog extends ConsumerStatefulWidget {
  const ProductDialog({super.key, this.product, this.initialBarcode, this.accessories = false});
  final Product? product;
  final String? initialBarcode;
  final bool accessories;

  @override
  ConsumerState<ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends ConsumerState<ProductDialog> {
  final _form = GlobalKey<FormState>();
  late final p = widget.product;
  late final _name = TextEditingController(text: p?.name);
  late final _barcode = TextEditingController(text: p?.barcode ?? widget.initialBarcode);
  late final _category = TextEditingController(text: widget.accessories ? visibleProductCategory(p?.category) : p?.category);
  late final _cost = TextEditingController(text: p == null ? '' : moneyInput(p!.costCents));
  late final _price = TextEditingController(text: p == null ? '' : moneyInput(p!.priceCents));
  late final _qty = TextEditingController(text: p == null ? '' : p!.formattedQty);
  late final _low = TextEditingController(text: '${p?.lowStock ?? 2}');
  late bool _track = p?.trackStock ?? true;
  late bool _serialized = false;
  late final _warranty = TextEditingController(text: '${p?.warrantyMonths ?? 0}');
  bool _busy = false;
  String? _error;
  String? _imageFileId;
  bool _imageChanged = false;

  @override
  void initState() { super.initState(); _imageFileId = p?.imageFileId; }

  bool get _isNew => p == null;

  @override
  void dispose() {
    for (final c in [_name, _barcode, _category, _cost, _price, _qty, _low, _warranty]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _generateBarcode() async {
    final res = await ref.read(sessionProvider).value!.api!.post('/api/products/barcode');
    setState(() => _barcode.text = res['barcode'] as String);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (widget.accessories && _category.text.trim().isEmpty) {
      setState(() => _error = 'يرجى تحديد تصنيف الملحق أولاً');
      return;
    }
    final isOwner = ref.read(sessionProvider).value!.user!.isOwner;
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = ref.read(sessionProvider).value!.api!;
    try {
      final body = {
        'name': _name.text,
        'barcode': _barcode.text,
        'category': widget.accessories ? storedAccessoriesCategory(_category.text) : _category.text,
        if (isOwner || _isNew) 'costCents': parseMoney(_cost.text) ?? 0,
        'priceCents': parseMoney(_price.text) ?? 0,
        'lowStock': int.tryParse(latinDigits(_low.text)) ?? 0,
        'trackStock': _track,
        'serialized': _serialized,
        'warrantyMonths': int.tryParse(latinDigits(_warranty.text)) ?? 0,
        if (_imageChanged) 'imageFileId': _imageFileId,
      };
      if (_isNew) {
        await api.post('/api/products', {...body, 'qty': int.tryParse(latinDigits(_qty.text)) ?? 0});
      } else {
        await api.patch('/api/products/${p!.id}', body);
        final newQty = int.tryParse(latinDigits(_qty.text));
        if (isOwner && newQty != null && newQty != p!.qty) {
          await api.post('/api/products/${p!.id}/adjust', {'setQty': newQty, 'reason': 'count', 'note': 'تعديل من شاشة الصنف'});
        }
      }
      ref.invalidate(productsProvider);
      ref.invalidate(categoriesProvider);
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(context, _isNew ? 'تمت إضافة "${_name.text}"' : 'تم الحفظ');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive() async {
    await ref.read(sessionProvider).value!.api!.patch('/api/products/${p!.id}', {'active': false});
    ref.invalidate(productsProvider);
    ref.invalidate(categoriesProvider);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).value!.user!;
    final categories = ref.watch(categoriesProvider).value ?? const <String>[];
    final canEditQty = _isNew || user.isOwner;
    return AlertDialog(
      title: Text(_isNew ? 'صنف جديد' : p!.name),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isNew)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Wrap(spacing: 8, runSpacing: 4, children: [
                      PopupMenuButton<int>(
                        tooltip: 'قوالب المنتجات العامة',
                        onSelected: (index) {
                          final t = _productTemplates[index];
                          setState(() {
                            _name.text = t.label; _category.text = t.category;
                            _cost.text = (t.cost / 100).toStringAsFixed(2);
                            _price.text = (t.price / 100).toStringAsFixed(2);
                            _serialized = false; _track = true;
                            _warranty.text = '0';
                            if (t.serialized) _qty.text = '0';
                          });
                        },
                        itemBuilder: (_) => [for (var i=0; i<_productTemplates.length; i++) PopupMenuItem(value:i, child:Text(_productTemplates[i].label))],
                        child: const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.dashboard_customize_outlined, size: 18), SizedBox(width: 6),
                          Text('قوالب المنتجات الأخرى'), Icon(Icons.arrow_drop_down),
                        ])),
                      ),
                    ]),
                  ),
                TextFormField(
                  controller: _name,
                  autofocus: _isNew,
                  decoration: const InputDecoration(labelText: 'اسم الصنف *'),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'يُرجى إدخال اسم الصنف' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _barcode,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'الرمز الشريطي (امسحه بالقارئ أو اتركه فارغاً)',
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (cameraScanSupported)
                          IconButton(
                            icon: const Icon(Icons.photo_camera_rounded),
                            onPressed: () async {
                              final c = await scanBarcode(context);
                              if (c != null) setState(() => _barcode.text = c);
                            },
                          ),
                        IconButton(tooltip: 'إنشاء رمز شريطي جديد', icon: const Icon(Icons.auto_awesome_rounded), onPressed: _generateBarcode),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  if (_imageFileId != null)
                    _ProductImageThumbnail(fileId: _imageFileId!, size: 88)
                  else
                    Container(width: 88, height: 88,
                      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.image_outlined, size: 34)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('صورة الصنف', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text('اختر صورة من الجهاز أو التقطها. تُحفظ على خادم المحل.', style: Theme.of(context).textTheme.bodySmall),
                    TextButton.icon(
                      onPressed: _busy ? null : () async {
                        try {
                          final id = await captureAndUploadPhoto(context, ref, 'product');
                          if (id != null && mounted) setState(() { _imageFileId = id; _imageChanged = true; });
                        } catch (e) { if (context.mounted) showMessage(context, errorText(e)); }
                      },
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(_imageFileId == null ? 'إضافة صورة' : 'تغيير الصورة'),
                    ),
                    if (_imageFileId != null)
                      TextButton.icon(
                        onPressed: _busy ? null : () => setState(() { _imageFileId = null; _imageChanged = true; }),
                        icon: const Icon(Icons.delete_outline), label: const Text('إزالة الصورة')),
                  ])),
                ]),
                const SizedBox(height: 12),
                SuggestField(
                  controller: _category,
                  label: widget.accessories ? 'القسم' : 'القسم (مثلاً: مواد غذائية، مشروبات، منظفات)',
                  options: () => widget.accessories
                      ? accessoryCategorySuggestions(categories)
                      : categories.where((c) => !isAccessoriesCategory(c)).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (user.isOwner || _isNew) ...[
                      Expanded(
                        child: MoneyField(controller: _cost, label: 'سعر الشراء'),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: MoneyField(controller: _price, label: 'سعر البيع *', validator: (c) => (c ?? 0) <= 0 ? 'يُرجى إدخال السعر' : null),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (!_serialized)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('متابعة الكمية في المخزون'),
                    subtitle: const Text('عطّلها للخدمات أو الأصناف التي لا تُتابع كميتها'),
                    value: _track,
                    onChanged: (v) => setState(() => _track = v),
                  ),
                if (_track && !_serialized)
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _qty,
                          enabled: canEditQty,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(labelText: _isNew ? 'الكمية الموجودة' : 'الكمية (الجرد)'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _low,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'نبّهني عند وصول الكمية إلى'),
                        ),
                      ),
                    ],
                  ),
                if (!_isNew && _track && !_serialized) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.tonalIcon(
                      onPressed: () async {
                        Navigator.pop(context);
                        await showDialog<void>(context: context, builder: (_) => AddStockDialog(product: p!));
                      },
                      icon: const Icon(Icons.add_box_rounded),
                      label: Text('إضافة كمية مستلمة (الموجود ${p!.formattedQty})'),
                    ),
                  ),
                ],
                if (!_isNew && user.isOwner) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => _MovesDialog(product: p!),
                      ),
                      icon: const Icon(Icons.history_rounded),
                      label: const Text('حركة الصنف'),
                    ),
                  ),
                ],
                if (_error != null) ...[const SizedBox(height: 12), ErrorBanner(_error!)],
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (!_isNew && user.isOwner)
          TextButton(
            onPressed: _busy ? null : _archive,
            child: Text('إيقاف الصنف', style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
        SizedBox(
          width: 120,
          child: BusyButton(label: 'حفظ', busy: _busy, onPressed: _save),
        ),
      ],
    );
  }
}

/// إضافة كمية مستلمة: يُعرض الرصيد الحالي، وتُدخل الكمية المستلمة، ويُحسب الإجمالي تلقائياً قبل الحفظ.
class AddStockDialog extends ConsumerStatefulWidget {
  const AddStockDialog({super.key, required this.product});
  final Product product;

  @override
  ConsumerState<AddStockDialog> createState() => _AddStockDialogState();
}

class _AddStockDialogState extends ConsumerState<AddStockDialog> {
  final _qty = TextEditingController();
  final _cost = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _cost.dispose();
    super.dispose();
  }

  int? get _added {
    final v = int.tryParse(latinDigits(_qty.text.trim()));
    return v == null || v <= 0 ? null : v;
  }

  Future<void> _save() async {
    final added = _added;
    if (added == null) return setState(() => _error = 'يُرجى إدخال الكمية المستلمة');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final cost = parseMoney(_cost.text);
      final res = await ref.read(sessionProvider).value!.api!.post('/api/products/${widget.product.id}/adjust', {
        'qtyChange': added,
        'reason': 'purchase',
        'note': 'كمية مستلمة',
        if (cost != null && cost > 0) 'costCents': cost,
      });
      ref.invalidate(productsProvider);
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(context, '${widget.product.name}: بقى ${(res['product'] as Map)['qty']}');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final added = _added;
    final isOwner = ref.watch(sessionProvider).value!.user!.isOwner;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget box(String label, String value, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(label, style: text.bodySmall),
              Text(value, style: text.titleLarge?.bold.copyWith(color: color), textAlign: TextAlign.center),
            ]),
          ),
        );
    return AlertDialog(
      title: Text('إضافة كمية: ${p.name}'),
      content: SizedBox(
        width: 400,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            box('الرصيد الحالي', '${p.formattedQty}', scheme.outline),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.add_rounded)),
            box('الكمية المستلمة', added == null ? '—' : '$added', brandOrange),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('=', style: TextStyle(fontSize: 22))),
            box('سيصبح', '${p.qtyMilli / 1000 + (added ?? 0)}', scheme.primary),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: _qty,
            autofocus: true,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(labelText: 'الكمية المستلمة حديثاً'),
          ),
          if (isOwner) ...[
            const SizedBox(height: 10),
            MoneyField(controller: _cost, label: 'المبلغ المدفوع (اختياري، لتحديث سعر الشراء)'),
          ],
          if (_error != null) ...[const SizedBox(height: 10), ErrorBanner(_error!)],
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
        SizedBox(width: 120, child: BusyButton(label: 'حفظ', busy: _busy, onPressed: _save)),
      ],
    );
  }
}

const _moveReasons = {
  'initial': 'رصيد أول المدة',
  'sale': 'بيع',
  'return': 'مرتجع من عميل',
  'purchase': 'شراء / وارد',
  'count': 'جرد',
  'damaged': 'تالف',
  'lost': 'فاقد',
  'return_supplier': 'مرتجع للمورد',
  'import': 'استيراد',
  'repair': 'صيانة',
  'transfer_out': 'تحويل إلى فرع آخر',
  'transfer_in': 'تحويل من فرع آخر',
  'other': 'أخرى',
};

class _MovesDialog extends ConsumerWidget {
  const _MovesDialog({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(sessionProvider).value!.api!;
    return AlertDialog(
      title: Text('حركة: ${product.name}'),
      content: SizedBox(
        width: 460,
        height: 460,
        child: FutureBuilder(
          future: api.get('/api/products/${product.id}/moves'),
          builder: (context, snap) {
            if (snap.hasError) return ErrorBanner(errorText(snap.error!));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final moves = (snap.data!['moves'] as List).cast<Map<String, dynamic>>();
            if (moves.isEmpty) return const Center(child: Text('لا توجد حركات'));
            return ListView.separated(
              itemCount: moves.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final m = moves[i];
                final change = m['change'] as int;
                return ListTile(
                  dense: true,
                  leading: Text(
                    change > 0 ? '+$change' : '$change',
                    style: TextStyle(color: change > 0 ? const Color(0xFF16A34A) : Theme.of(context).colorScheme.error).bold,
                  ),
                  title: Text(_moveReasons[m['reason']] ?? '${m['reason']}'),
                  subtitle: Text(
                    '${formatDateTime(parseDate(m['createdAt'])!)}${m['userName'] != null ? ' • ${m['userName']}' : ''}${m['note'] != null ? '\n${m['note']}' : ''}',
                  ),
                  trailing: Text('الرصيد ${m['after']}'),
                );
              },
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('قفل'))],
    );
  }
}

class _LabelsDialog extends ConsumerStatefulWidget {
  const _LabelsDialog({required this.products});
  final List<Product> products;

  @override
  ConsumerState<_LabelsDialog> createState() => _LabelsDialogState();
}

class _LabelsDialogState extends ConsumerState<_LabelsDialog> {
  late final Map<String, int> _copies = {for (final p in widget.products) p.id: 0};
  bool _a4 = false;

  @override
  Widget build(BuildContext context) {
    final total = _copies.values.fold<int>(0, (s, c) => s + c);
    return AlertDialog(
      title: const Text('طباعة ملصقات الرموز الشريطية'),
      content: SizedBox(
        width: 460,
        height: 480,
        child: Column(
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('طابعة ستيكر (50×30)')),
                ButtonSegment(value: true, label: Text('ورق A4')),
              ],
              selected: {_a4},
              onSelectionChanged: (s) => setState(() => _a4 = s.first),
            ),
            const SizedBox(height: 8),
            if (widget.products.isEmpty) const Expanded(child: Center(child: Text('لا توجد أصناف لها رموز شريطية في القائمة'))),
            Expanded(
              child: ListView(
                children: [
                  for (final p in widget.products)
                    ListTile(
                      dense: true,
                      title: Text(p.name),
                      subtitle: Text(p.barcode!, textDirection: TextDirection.ltr, textAlign: TextAlign.right),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_rounded),
                            onPressed: () => setState(() => _copies[p.id] = (_copies[p.id]! - 1).clamp(0, 999)),
                          ),
                          Text('${_copies[p.id]}'),
                          IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => setState(() => _copies[p.id] = _copies[p.id]! + 1)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: total == 0
              ? null
              : () {
                  final items = [
                    for (final p in widget.products)
                      if (_copies[p.id]! > 0) (product: p, copies: _copies[p.id]!),
                  ];
                  Navigator.pop(context);
                  printBarcodeLabels(context, ref, items, a4: _a4);
                },
          child: Text('طباعة $total'),
        ),
      ],
    );
  }
}

/// يُستخدم في شاشة نقطة البيع عند مسح رمز شريطي غير مسجل؛ لفتح شاشة إضافة صنف جديد بهذا الرمز.
Future<void> addProductWithBarcode(BuildContext context, String barcode) => showDialog<void>(
  context: context,
  builder: (_) => ProductDialog(initialBarcode: barcode),
);
