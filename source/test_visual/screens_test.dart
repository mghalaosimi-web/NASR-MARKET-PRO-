// ignore_for_file: invalid_use_of_visible_for_testing_member
// بيرسم الشاشات الأساسية ببيانات تجريبية ويحفظها كصور PNG للمراجعة.
// التشغيل:  flutter test test_visual --update-goldens
import 'dart:io';

import 'package:abdulmalik_erp/src/core/api_client.dart';
import 'package:abdulmalik_erp/src/core/app_config.dart';
import 'package:abdulmalik_erp/src/core/models.dart';
import 'package:abdulmalik_erp/src/core/session.dart';
import 'package:abdulmalik_erp/src/core/shop.dart';
import 'package:abdulmalik_erp/src/core/ticket_models.dart';
import 'package:abdulmalik_erp/src/core/theme.dart';
import 'package:abdulmalik_erp/src/features/home/home_shell.dart';
import 'package:abdulmalik_erp/src/features/home/providers.dart';
import 'package:abdulmalik_erp/src/core/pos_models.dart';
import 'package:abdulmalik_erp/src/features/inventory/products_screen.dart';
import 'package:abdulmalik_erp/src/features/pos/cart.dart';
import 'package:abdulmalik_erp/src/features/pos/cash_screen.dart';
import 'package:abdulmalik_erp/src/features/pos/pos_screen.dart';
import 'package:abdulmalik_erp/src/features/pos/providers.dart';
import 'package:abdulmalik_erp/src/features/tickets/providers.dart';
import 'package:abdulmalik_erp/src/features/services/services_screen.dart';
import 'package:abdulmalik_erp/src/features/reports/reports_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSession extends SessionController {
  @override
  Future<Session> build() async => Session(
    SessionStatus.ready,
    api: ApiClient('http://fake'),
    info: ServerInfo(
      serverId: 'x',
      setupDone: true,
      version: '0.1.0',
      api: 1,
      shopName: 'أسواق نصر',
      branchName: 'الفرع الرئيسي',
    ),
    user: AppUser(
      id: 'u1',
      name: 'أحمد حسن',
      username: 'ahmed',
      role: Role.owner,
      active: true,
    ),
  );
}

final _testNow = DateTime.utc(2026, 10, 15, 12);

Future<void> _loadFonts() async {
  Future<void> load(String family, String path) async {
    final loader = FontLoader(family)
      ..addFont(
        Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
      );
    await loader.load();
  }

  await load('Cairo', 'assets/fonts/Cairo-Variable.ttf');
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter';
  await load(
    'MaterialIcons',
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
}

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget home,
  Size size, {
  Brightness brightness = Brightness.light,
}) async {
  SharedPreferences.setMockInitialValues({
    'flutter.mode': 'server',
    'mode': 'server',
  });
  final config = await AppConfig.load();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        appConfigProvider.overrideWithValue(config),
        sessionProvider.overrideWith(_FakeSession.new),
        shopProvider.overrideWith(
          (ref) async => ShopProfile({
            'name': 'أسواق نصر',
            'phone': '0100 555 6677',
            'receiptPaper': '80mm',
            'trackingBaseUrl': 'https://nasr-market.example.invalid',
          }),
        ),
        dashboardProvider.overrideWith(
          (ref) async => DashboardStats({
            'salesTodayCount': 3,
            'salesTodayCents': 420000,
            'salesCollectedTodayCents': 420000,
            'lowStockCount': 1,
          }),
        ),
        staffProvider.overrideWith(
          (ref) async => [
            StaffMember({'id': 'u1', 'name': 'أحمد حسن', 'role': 'owner'}),
            StaffMember({'id': 'u2', 'name': 'محمد', 'role': 'reception'}),
          ],
        ),
        productsProvider.overrideWith(
          (ref, q) async => (
            items: _products,
            count: _products.length,
            lowCount: 1,
            stockValueCents: 1845000,
          ),
        ),
        categoriesProvider.overrideWith(
          (ref) async => ['مواد غذائية', 'مشروبات', 'ألبان وأجبان', 'منظفات', 'مستلزمات منزلية'],
        ),
        cartProvider.overrideWith(_FakeCart.new),
        cashCurrentProvider.overrideWith(
          (ref) async => (
            session: _session,
            categories: ['إيجار', 'كهرباء', 'أكل وشرب', 'أخرى'],
          ),
        ),
        unitsProvider.overrideWith((ref, q) async => <PhoneUnit>[]),
        walletsProvider.overrideWith(
          (ref) async => (wallets: _wallets, todayCommissionCents: 11200),
        ),
        reportProvider.overrideWith((ref, k) async => _report()),
        licenseProvider.overrideWith(
          (ref) async => {
            'state': 'trial',
            'daysLeft': 9,
            'plan': 'trial',
            'deviceCode': 'ABCDE-FGH23',
            'devices': 3,
          },
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar', 'EG'),
        supportedLocales: const [Locale('ar', 'EG')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(brightness),
        home: Consumer(
          builder: (context, ref, _) =>
              ref.watch(sessionProvider).hasValue ? home : const SizedBox(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/$name.png'),
  );
}

void main() {
  setUpAll(_loadFonts);
  const desktop = Size(1280, 800);
  const phone = Size(400, 860);

  testWidgets(
    'dashboard desktop',
    (t) => _shot(t, 'dashboard_desktop', const HomeShell(), desktop),
  );
  testWidgets(
    'dashboard phone',
    (t) => _shot(t, 'dashboard_phone', const HomeShell(), phone),
  );
  testWidgets(
    'pos desktop',
    (t) => _shot(t, 'pos_desktop', const PosScreen(), desktop),
  );
  testWidgets(
    'pos phone',
    (t) => _shot(t, 'pos_phone', const PosScreen(), phone),
  );
  testWidgets(
    'products desktop',
    (t) => _shot(t, 'products_desktop', const ProductsScreen(), desktop),
  );
  testWidgets(
    'cash desktop',
    (t) => _shot(t, 'cash_desktop', const CashScreen(), const Size(1280, 1000)),
  );
  testWidgets(
    'wallets desktop',
    (t) => _shot(t, 'wallets_desktop', const ServicesScreen(), desktop),
  );
  testWidgets(
    'reports desktop',
    (t) => _shot(
      t,
      'reports_desktop',
      const ReportsScreen(),
      const Size(1280, 1500),
    ),
  );
  testWidgets(
    'reports phone',
    (t) =>
        _shot(t, 'reports_phone', const ReportsScreen(), const Size(400, 1400)),
  );
  testWidgets(
    'shell small laptop',
    (t) => _shot(
      t,
      'shell_small_laptop',
      const HomeShell(),
      const Size(1366, 640),
    ),
  );
}

final _products = [
  Product({
    'id': 'p1',
    'name': 'أرز بسمتي 5 كجم',
    'barcode': 'DEMO-GROCERY-001',
    'category': 'مواد غذائية',
    'costCents': 3000,
    'priceCents': 7500,
    'qty': 24,
    'lowStock': 3,
    'trackStock': true,
  }),
  Product({
    'id': 'p2',
    'name': 'زيت دوار الشمس 1.5 لتر',
    'barcode': 'DEMO-GROCERY-002',
    'category': 'مواد غذائية',
    'costCents': 28000,
    'priceCents': 45000,
    'qty': 2,
    'lowStock': 3,
    'trackStock': true,
  }),
  Product({
    'id': 'p3',
    'name': 'حليب كامل الدسم 1 لتر',
    'barcode': 'DEMO-DAIRY-001',
    'category': 'ألبان وأجبان',
    'costCents': 22000,
    'priceCents': 35000,
    'qty': 9,
    'lowStock': 2,
    'trackStock': true,
  }),
  Product({
    'id': 'p4',
    'name': 'مياه شرب 600 مل',
    'barcode': 'DEMO-DRINK-001',
    'category': 'مشروبات',
    'costCents': 1500,
    'priceCents': 5000,
    'qty': 60,
    'lowStock': 10,
    'trackStock': true,
  }),
  Product({
    'id': 'p5',
    'name': 'منظف أرضيات 1 لتر',
    'barcode': null,
    'category': 'مواد غذائية',
    'costCents': 2500,
    'priceCents': 6000,
    'qty': 0,
    'lowStock': 5,
    'trackStock': true,
  }),
  Product({
    'id': 'p6',
    'name': 'خدمة توصيل الطلبات',
    'barcode': null,
    'category': null,
    'costCents': 0,
    'priceCents': 2000,
    'qty': 0,
    'lowStock': 0,
    'trackStock': false,
  }),
];

class _FakeCart extends CartController {
  @override
  CartState build() => CartState(
    lines: [
      CartLine(_products[0], qty: 2),
      CartLine(_products[1]),
      CartLine(_products[3], qty: 1, unitPriceCents: 4000),
    ],
    discountCents: 1000,
  );
}

final _session = CashSession({
  'id': 's1',
  'openedAt': _testNow
      .subtract(const Duration(hours: 7))
      .toUtc()
      .toIso8601String(),
  'openedBy': 'سارة',
  'openingCashCents': 50000,
  'byMethod': {
    'cash': 437000,
    'vodafoneCash': 45000,
    'instapay': 0,
    'card': 0,
    'other': 0,
  },
  'byType': {'sale': 512000, 'expense': -30000},
  'expectedCashCents': 487000,
  'moves': [
    {
      'id': 'm1',
      'type': 'sale',
      'amountCents': 60000,
      'method': 'cash',
      'note': 'فاتورة #12',
      'userName': 'سارة',
      'createdAt': _testNow
          .subtract(const Duration(minutes: 5))
          .toUtc()
          .toIso8601String(),
    },
    {
      'id': 'm2',
      'type': 'expense',
      'amountCents': -30000,
      'method': 'cash',
      'category': 'أكل وشرب',
      'userName': 'سارة',
      'createdAt': _testNow
          .subtract(const Duration(hours: 1))
          .toUtc()
          .toIso8601String(),
    },
    {
      'id': 'm3',
      'type': 'sale',
      'amountCents': 200000,
      'method': 'cash',
      'note': 'فاتورة مبيعات #1004',
      'userName': 'أحمد حسن',
      'createdAt': _testNow
          .subtract(const Duration(hours: 2))
          .toUtc()
          .toIso8601String(),
    },
    {
      'id': 'm4',
      'type': 'sale',
      'amountCents': 45000,
      'method': 'vodafoneCash',
      'note': 'فاتورة #11',
      'userName': 'سارة',
      'createdAt': _testNow
          .subtract(const Duration(hours: 3))
          .toUtc()
          .toIso8601String(),
    },
  ],
});

final _wallets = [
  Wallet({
    'id': 'w1',
    'name': 'فودافون كاش',
    'kind': 'vodafone',
    'phone': '01001234567',
    'balanceCents': 1250000,
    'todayCount': 14,
    'todayCommissionCents': 8500,
  }),
  Wallet({
    'id': 'w2',
    'name': 'إنستاباي',
    'kind': 'instapay',
    'balanceCents': 430000,
    'todayCount': 3,
    'todayCommissionCents': 1500,
  }),
  Wallet({
    'id': 'w3',
    'name': 'فوري',
    'kind': 'fawry',
    'balanceCents': 90000,
    'todayCount': 6,
    'todayCommissionCents': 1200,
  }),
];

Map<String, dynamic> _report() {
  final days = [
    for (var i = 0; i < 26; i++)
      {
        'date': _testNow
            .subtract(Duration(days: 25 - i))
            .toIso8601String()
            .substring(0, 10),
        'sales': 80000 + (i * 37 % 11) * 30000,
                'expenses': 10000,
      },
  ];
  return {
    'netProfitCents': 3825000,
    'sales': {
      'count': 214,
      'revenueCents': 5230000,
      'costCents': 3100000,
      'profitCents': 2130000,
      'discountCents': 42000,
      'returnsCents': 18000,
      'topProducts': [
        {
          'name': 'أرز بسمتي 5 كجم',
          'qty': 64,
          'revenue': 480000,
          'profit': 288000,
        },
        {
          'name': 'زيت دوار الشمس 1.5 لتر',
          'qty': 21,
          'revenue': 945000,
          'profit': 357000,
        },
      ],
      'byCashier': [],
    },
    'services': {
      'commissionCents': 145000,
      'byWallet': [
        {'name': 'فودافون كاش', 'count': 310, 'commission': 120000},
      ],
    },
    'expenses': {
      'totalCents': 260000,
      'byCategory': [
        {'name': 'إيجار', 'total': 200000},
        {'name': 'كهرباء', 'total': 60000},
      ],
    },
    'cashDifferenceCents': -500,
    'daily': days,
    'stock': {
      'valueCents': 18450000,
      'deadStock': [
        {'name': 'بسكويت ويفر', 'qty': 14, 'value': 42000},
      ],
      'lowStock': [],
    },
    'receivables': {
      'totalCents': 340000,
      'customers': [
        {'name': 'كريم سامي', 'phone': '01112223334', 'balanceCents': 250000},
      ],
    },
    'payables': {
      'totalCents': 1200000,
      'suppliers': [
        {'name': 'مؤسسة توريد المواد الغذائية', 'balanceCents': 1200000},
      ],
    },
  };
}
