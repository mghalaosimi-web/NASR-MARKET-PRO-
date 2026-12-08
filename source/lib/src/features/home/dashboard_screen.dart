import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_config.dart';
import '../../core/format.dart';
import '../../core/locale.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../inventory/products_screen.dart';
import '../inventory/inventory_count_screen.dart';
import '../pos/cash_screen.dart';
import '../pos/pos_screen.dart';
import '../purchases/purchases_screen.dart';
import '../reports/reports_screen.dart';
import 'providers.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  void _open(BuildContext context, Widget page) => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => page),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value!;
    final info = session.info!;
    final ar = ref.watch(localeProvider).languageCode == 'ar';
    final isServer = ref.read(appConfigProvider).mode == AppMode.server;
    final stats = ref.watch(dashboardProvider);
    final s = stats.value;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(ar ? 'لوحة إدارة السوبر ماركت' : 'Supermarket dashboard')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(dashboardProvider.future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: scheme.primaryContainer,
                    child: Icon(Icons.storefront_rounded, color: scheme.onPrimaryContainer, size: 30),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(info.shopName?.isNotEmpty == true ? info.shopName! : 'NASR MARKET PRO', style: text.titleLarge?.bold),
                    Text(info.branchName ?? (ar ? 'إدارة المبيعات والمخزون' : 'Sales and inventory management'), style: TextStyle(color: scheme.onSurfaceVariant)),
                  ])),
                  _ConnectionChip(isServer: isServer, ar: ar),
                ]),
              ),
            ),
            if (stats.hasError) ...[const SizedBox(height: 12), ErrorBanner(errorText(stats.error!))],
            const SizedBox(height: 18),
            Text(ar ? 'ملخص اليوم' : 'Today at a glance', style: text.titleMedium?.bold),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, c) {
              final columns = c.maxWidth >= 900 ? 4 : 2;
              final cards = [
                _MetricCard(icon: Icons.payments_rounded, label: ar ? 'إجمالي المبيعات' : 'Sales total', value: s == null ? '—' : money(s.salesTodayCents), color: brandBlue),
                _MetricCard(icon: Icons.receipt_long_rounded, label: ar ? 'عدد الفواتير' : 'Invoices', value: '${s?.salesTodayCount ?? 0}', color: const Color(0xFF0D9488)),
                _MetricCard(icon: Icons.inventory_2_rounded, label: ar ? 'أصناف منخفضة المخزون' : 'Low-stock items', value: '${s?.lowStockCount ?? 0}', color: brandOrange),
                _MetricCard(icon: Icons.account_balance_wallet_rounded, label: ar ? 'المحصّل من المبيعات' : 'Collected from sales', value: money(s?.salesCollectedTodayCents ?? 0), color: const Color(0xFF16A34A)),
              ];
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: c.maxWidth / columns / 150,
                children: cards,
              );
            }),
            const SizedBox(height: 22),
            Text(ar ? 'اختصارات العمل' : 'Quick actions', style: text.titleMedium?.bold),
            const SizedBox(height: 10),
            _ActionTile(icon: Icons.point_of_sale_rounded, title: ar ? 'بدء عملية بيع' : 'Start a sale', subtitle: ar ? 'امسح الباركود أو ابحث عن الصنف' : 'Scan a barcode or search for an item', onTap: () => _open(context, const PosScreen())),
            const SizedBox(height: 8),
            _ActionTile(icon: Icons.inventory_2_rounded, title: ar ? 'إدارة الأصناف والمخزون' : 'Manage products and stock', subtitle: ar ? 'إضافة الأصناف وتحديث الأسعار والكميات' : 'Add products and update prices and quantities', onTap: () => _open(context, const ProductsScreen())),
            const SizedBox(height: 8),
            if (session.user!.isOwner) ...[
              _ActionTile(icon: Icons.fact_check_rounded, title: ar ? 'الجرد الفعلي' : 'Physical stock count', subtitle: ar ? 'مطابقة الأرصدة والدفعات مع الكميات الفعلية' : 'Reconcile book stock and batches against physical quantities', onTap: () => _open(context, const InventoryCountScreen())),
              const SizedBox(height: 8),
            ],
            _ActionTile(icon: Icons.local_shipping_rounded, title: ar ? 'تسجيل مشتريات جديدة' : 'Record a purchase', subtitle: ar ? 'استلام البضائع وتحديث رصيد المورد' : 'Receive goods and update supplier balances', onTap: () => _open(context, const PurchasesScreen())),
            const SizedBox(height: 8),
            _ActionTile(icon: Icons.account_balance_wallet_rounded, title: ar ? 'إدارة الخزنة' : 'Manage cash drawer', subtitle: ar ? 'فتح الوردية ومراجعة حركة النقد' : 'Open a shift and review cash movements', onTap: () => _open(context, const CashScreen())),
            const SizedBox(height: 8),
            _ActionTile(icon: Icons.bar_chart_rounded, title: ar ? 'التقارير' : 'Reports', subtitle: ar ? 'مراجعة أداء المبيعات والأرباح والمخزون' : 'Review sales, profit and inventory performance', onTap: () => _open(context, const ReportsScreen())),
          ],
        ),
      ),
    );
  }
}

class _ConnectionChip extends StatelessWidget {
  const _ConnectionChip({required this.isServer, required this.ar});
  final bool isServer;
  final bool ar;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF16A34A);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.circle, size: 9, color: green),
        const SizedBox(width: 6),
        Text(isServer ? (ar ? 'الخادم يعمل' : 'Server online') : (ar ? 'متصل بالخادم' : 'Connected'), style: const TextStyle(color: green, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.icon, required this.label, required this.value, required this.color});
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, color: color, size: 22),
      const SizedBox(height: 8),
      Text(label, style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 2),
      Text(value, style: text.titleLarge?.bold, maxLines: 1, overflow: TextOverflow.ellipsis),
    ])));
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: CircleAvatar(child: Icon(icon)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
}
