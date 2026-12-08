import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session.dart';
import '../../widgets/common.dart';

class InventoryCountScreen extends ConsumerStatefulWidget {
  const InventoryCountScreen({super.key});

  @override
  ConsumerState<InventoryCountScreen> createState() =>
      _InventoryCountScreenState();
}

class _InventoryCountScreenState extends ConsumerState<InventoryCountScreen> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() =>
      ref.read(sessionProvider).value!.api!.get('/api/inventory/counts');

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next;
  }

  Future<void> _startCount() async {
    final api = ref.read(sessionProvider).value!.api!;
    try {
      final response = await api.get('/api/warehouses');
      final warehouses = (response['warehouses'] as List)
          .cast<Map>()
          .where((w) => w['active'] == true)
          .toList();
      if (!mounted) return;
      if (warehouses.isEmpty) {
        showMessage(context, 'لا توجد مستودعات نشطة');
        return;
      }
      final defaultWarehouse = warehouses.firstWhere(
        (w) => w['isDefault'] == true,
        orElse: () => warehouses.first,
      );
      var selectedId = defaultWarehouse['id'] as String;
      final selected = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('بدء جرد فعلي'),
            content: DropdownButtonFormField<String>(
              initialValue: selectedId,
              decoration: const InputDecoration(labelText: 'المستودع'),
              items: [
                for (final w in warehouses)
                  DropdownMenuItem(
                    value: w['id'] as String,
                    child: Text(w['name'] as String),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setDialogState(() => selectedId = value);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, selectedId),
                child: const Text('متابعة'),
              ),
            ],
          ),
        ),
      );
      if (selected == null || !mounted) return;
      final result = await api.post('/api/inventory/counts', {
        'warehouseId': selected,
      });
      await _refresh();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => InventoryCountDetailScreen(
            countId: result['count']['id'] as String,
          ),
        ),
      );
      await _refresh();
    } catch (error) {
      if (mounted) showMessage(context, errorText(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(sessionProvider).value!.user!.isOwner) {
      return const Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline,
          message: 'إدارة الجرد الفعلي متاحة لمالك المحل فقط.',
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('الجرد الفعلي'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startCount,
        icon: const Icon(Icons.playlist_add_check),
        label: const Text('بدء جرد'),
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: ErrorBanner(errorText(snapshot.error!)),
              ),
            );
          }
          final rows = (snapshot.data?['counts'] as List? ?? const [])
              .cast<Map>();
          if (rows.isEmpty) {
            return const EmptyState(
              icon: Icons.fact_check_outlined,
              message: 'لا توجد مستندات جرد. ابدأ جرداً لمقارنة الرصيد الدفتري بالكميات الفعلية.',
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: rows.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final row = rows[index];
                final status = row['status'] == 'approved' ? 'معتمد' : 'مسودة';
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.fact_check_outlined),
                    ),
                    title: Text('جرد رقم ${row['number']}'),
                    subtitle: Text(
                      '${row['warehouseName']} • ${row['countedItems']}/${row['itemCount']} صنف • $status',
                    ),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => InventoryCountDetailScreen(
                            countId: row['id'] as String,
                          ),
                        ),
                      );
                      await _refresh();
                    },
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class InventoryCountDetailScreen extends ConsumerStatefulWidget {
  const InventoryCountDetailScreen({super.key, required this.countId});
  final String countId;

  @override
  ConsumerState<InventoryCountDetailScreen> createState() =>
      _InventoryCountDetailScreenState();
}

class _InventoryCountDetailScreenState
    extends ConsumerState<InventoryCountDetailScreen> {
  late Future<Map<String, dynamic>> _future;
  final Map<String, TextEditingController> _controllers = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final result = await ref
        .read(sessionProvider)
        .value!
        .api!
        .get('/api/inventory/counts/${widget.countId}');
    final items = (result['items'] as List).cast<Map>();
    for (final item in items) {
      if (item['batchTracked'] == true) {
        for (final batch in (item['batches'] as List).cast<Map>()) {
          final id = batch['batchId'] as String;
          _controllers.putIfAbsent(
            id,
            () => TextEditingController(
              text: batch['actualQtyMilli'] == null
                  ? ''
                  : _formatQty(batch['actualQtyMilli']),
            ),
          );
        }
      } else {
        final id = item['productId'] as String;
        _controllers.putIfAbsent(
          id,
          () => TextEditingController(
            text: item['actualQtyMilli'] == null
                ? ''
                : _formatQty(item['actualQtyMilli']),
          ),
        );
      }
    }
    return result;
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  int? _readQty(String id) {
    final raw = _controllers[id]?.text.trim() ?? '';
    final match = RegExp(r'^(\d+)(?:[.,](\d{1,3}))?$').firstMatch(raw);
    if (match == null) return null;
    final whole = int.parse(match.group(1)!);
    final fraction = int.parse((match.group(2) ?? '').padRight(3, '0'));
    return whole * 1000 + fraction;
  }

  List<Map<String, Object?>> _buildPayload(
    Map detail, {
    required bool allowPartial,
  }) {
    final payload = <Map<String, Object?>>[];
    for (final item in (detail['items'] as List).cast<Map>()) {
      final productId = item['productId'] as String;
      if (item['batchTracked'] == true) {
        final batches = (item['batches'] as List).cast<Map>();
        final batchPayload = <Map<String, Object?>>[];
        var incomplete = false;
        for (final batch in batches) {
          final quantity = _readQty(batch['batchId'] as String);
          if (quantity == null) {
            incomplete = true;
            break;
          }
          batchPayload.add({
            'batchId': batch['batchId'],
            'actualQtyMilli': quantity,
          });
        }
        if (incomplete || batches.isEmpty) {
          if (allowPartial) continue;
          throw FormatException(
            'أكمل كميات جميع دفعات الصنف ${item['productName']}',
          );
        }
        payload.add({'productId': productId, 'batches': batchPayload});
      } else {
        final quantity = _readQty(productId);
        if (quantity == null) {
          if (allowPartial) continue;
          throw FormatException(
            'أدخل كمية فعلية صحيحة للصنف ${item['productName']}',
          );
        }
        payload.add({'productId': productId, 'actualQtyMilli': quantity});
      }
    }
    if (payload.isEmpty) {
      throw const FormatException('أدخل كمية فعلية لصنف واحد على الأقل');
    }
    return payload;
  }

  Future<void> _save(Map detail, {required bool approve}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final payload = _buildPayload(detail, allowPartial: !approve);
      final api = ref.read(sessionProvider).value!.api!;
      await api.post('/api/inventory/counts/${widget.countId}/items', {
        'items': payload,
      });
      if (approve) {
        await api.post('/api/inventory/counts/${widget.countId}/approve', {});
      }
      final next = _load();
      setState(() => _future = next);
      await next;
      if (mounted) {
        showMessage(
          context,
          approve
              ? 'تم اعتماد الجرد وتسجيل فروقات المخزون'
              : 'تم حفظ كميات الجرد كمسودة',
        );
      }
    } catch (error) {
      if (mounted) showMessage(context, errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _formatQty(Object? value) {
    if (value == null) return '—';
    final milli = value as int;
    final whole = milli ~/ 1000;
    final fraction = milli.abs() % 1000;
    if (fraction == 0) return whole.toString();
    return '$whole.${fraction.toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل الجرد')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: ErrorBanner(errorText(snapshot.error!)));
          }
          final detail = snapshot.data!;
          final count = detail['count'] as Map;
          final items = (detail['items'] as List).cast<Map>();
          final editable = count['status'] == 'draft';
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Card(
                  child: ListTile(
                    title: Text('جرد رقم ${count['number']}'),
                    subtitle: Text(
                      '${count['warehouseName']} • ${editable ? 'مسودة' : 'معتمد'} • ${items.length} صنف',
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final isBatch = item['batchTracked'] == true;
                    final batches = (item['batches'] as List).cast<Map>();
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['productName'] as String,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'الرصيد الدفتري: ${_formatQty(item['expectedQtyMilli'])}',
                            ),
                            if (isBatch) ...[
                              const Divider(),
                              for (final batch in batches) ...[
                                Text(
                                  '${batch['batchNumber']} • انتهاء: ${batch['expiryDate']?.toString() ?? 'غير محدد'}',
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _controllers[batch['batchId']],
                                  enabled: editable && !_busy,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[0-9.,]'),
                                    ),
                                  ],
                                  decoration: InputDecoration(
                                    labelText:
                                        'الفعلي • الدفتري ${_formatQty(batch['expectedQtyMilli'])}',
                                    suffixText: 'وحدة',
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ] else
                              TextField(
                                controller: _controllers[item['productId']],
                                enabled: editable && !_busy,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[0-9.,]'),
                                  ),
                                ],
                                decoration: InputDecoration(
                                  labelText:
                                      'الكمية الفعلية • الدفتري ${_formatQty(item['expectedQtyMilli'])}',
                                  suffixText: 'وحدة',
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (editable)
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _save(detail, approve: false),
                            icon: const Icon(Icons.save_outlined),
                            label: const Text('حفظ المسودة'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _save(detail, approve: true),
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.verified),
                            label: const Text('اعتماد الجرد'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
