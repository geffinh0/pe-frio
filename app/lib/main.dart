import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'core/api.dart';
import 'core/auth.dart';
import 'core/push.dart';
import 'router.dart';
import 'theme.dart';
import 'widgets/recovery_code_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  await Push.init();
  final api = ApiClient();
  runApp(ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const _App()));
}

class _App extends ConsumerStatefulWidget {
  const _App();
  @override
  ConsumerState<_App> createState() => _AppState();
}

class _AppState extends ConsumerState<_App> {
  @override
  void initState() {
    super.initState();
    // 401 (ou conta suspensa) em qualquer chamada derruba a sessão
    ref.read(apiProvider).onUnauthorized = () => ref.read(authProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (prev, next) {
      final was = prev?.value != null, now = next.value != null;
      if (!was && now) Push.registerDevice(ref.read(apiProvider));
    });
    final pendingCode = ref.watch(pendingRecoveryCodeProvider);
    return MaterialApp.router(
      title: 'Pé-Frio',
      builder: (context, child) => Stack(children: [
        child ?? const SizedBox.shrink(),
        if (pendingCode != null) Positioned.fill(child: RecoveryCodeOverlay(code: pendingCode)),
      ]),
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
    );
  }
}
