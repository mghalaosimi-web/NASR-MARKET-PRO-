import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/locale.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';

final licenseProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final session = ref.watch(sessionProvider).value;
  final api = session?.api;
  if (api == null) throw StateError('لا يوجد اتصال بخادم المحل');
  return api.get('/api/license');
});

/// شريط حالة الترخيص. الإصدار الحالي مفتوح ولا يتطلب رمز تفعيل.
class LicenseBanner extends ConsumerWidget {
  const LicenseBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(licenseProvider).value;
    if (status == null || status['state'] == 'active') return const SizedBox.shrink();
    final ar = ref.watch(localeProvider).languageCode == 'ar';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ErrorBanner(ar
          ? 'تعذّر التحقق من حالة الإصدار؛ تحقق من اتصال الجهاز بخادم المحل.'
          : 'Could not verify edition status. Check the connection to the shop server.'),
    );
  }
}

/// صفحة معلومات الإصدار المفتوح؛ لا تعرض تدفقات تفعيل غير مدعومة من الخادم.
class LicenseScreen extends ConsumerWidget {
  const LicenseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ar = ref.watch(localeProvider).languageCode == 'ar';
    final data = ref.watch(licenseProvider);
    return Scaffold(
      appBar: AppBar(title: Text(ar ? 'حالة الإصدار' : 'Edition status')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: ErrorBanner(errorText(e))),
        data: (status) {
          final open = status['state'] == 'active' && status['plan'] == 'open';
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.verified_rounded, color: Colors.green, size: 28),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            open ? (ar ? 'الإصدار المفتوح نشط' : 'Open edition is active') : (ar ? 'حالة الإصدار' : 'Edition status'),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Text(ar
                          ? 'لا يحتاج هذا الإصدار إلى رمز تفعيل. تبقى بيانات المحل محلية على خادم المحل.'
                          : 'This edition does not require an activation code. Shop data remains local on the shop server.'),
                      const SizedBox(height: 12),
                      Text('${appName} ${appVersion}', textDirection: TextDirection.ltr),
                      Text(ar
                          ? 'عدد الأجهزة المتاح: ${status['devices'] ?? '—'}'
                          : 'Available devices: ${status['devices'] ?? '—'}'),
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
