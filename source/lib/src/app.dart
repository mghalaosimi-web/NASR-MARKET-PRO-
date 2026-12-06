import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/session.dart';
import 'core/shop.dart';
import 'core/app_info.dart';
import 'core/locale.dart';
import 'core/theme.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_shell.dart';
import 'features/setup/connect_screen.dart';
import 'features/setup/create_shop_screen.dart';
import 'features/setup/status_screens.dart';
import 'features/setup/welcome_screen.dart';

class NasrMarketApp extends ConsumerWidget {
  const NasrMarketApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      locale: ref.watch(localeProvider),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      home: const _SessionGate(),
    );
  }
}


/// Applies customer theme tokens only after an authenticated shop profile is available.
/// Legacy servers and failed profile reads retain the product's default theme.
class _BrandedHomeShell extends ConsumerWidget {
  const _BrandedHomeShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(shopProvider);
    return shop.when(
      data: (profile) => Theme(
        data: buildTheme(Theme.of(context).brightness, branding: profile.branding),
        child: const HomeShell(),
      ),
      loading: () => const HomeShell(),
      error: (_, __) => const HomeShell(),
    );
  }
}

/// بيختار الشاشة حسب حالة الجهاز: أول تشغيل، أو محتاج سيرفر، أو تسجيل دخول، أو جاهز.
class _SessionGate extends ConsumerWidget {
  const _SessionGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final value = session.value;
    if (value == null || session.isLoading) return const SplashScreen();

    return switch (value.status) {
      SessionStatus.chooseMode => const WelcomeScreen(),
      SessionStatus.needsServer => const ConnectScreen(),
      SessionStatus.serverFailed => ServerFailedScreen(message: value.error ?? ''),
      SessionStatus.unreachable => UnreachableScreen(message: value.error ?? ''),
      SessionStatus.needsSetup => const CreateShopScreen(),
      SessionStatus.needsLogin => const LoginScreen(),
      SessionStatus.ready => const _BrandedHomeShell(),
    };
  }
}
