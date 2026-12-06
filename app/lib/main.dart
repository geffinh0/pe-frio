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
  runApp(const ProviderScope(child: _Root()));
}

class _Root extends ConsumerStatefulWidget {
  const _Root();
  @override
  ConsumerState<_Root> createState() => _RootState();
}

class _RootState extends ConsumerState<_Root> {
  late final ApiClient _api = ApiClient(onUnauthorized: () => ref.read(authProvider.notifier).signOut());

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [apiProvider.overrideWithValue(_api)],
      child: const _App(),
    );
  }
}

class _App extends ConsumerWidget {
  const _App();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
