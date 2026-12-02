import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/auth.dart';
import '../core/config.dart';
import '../widgets/common.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _busy = false;
  final _dev = TextEditingController(text: 'dev');

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.read(authProvider.notifier);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(),
            Text('⚽ ${Config.appName}', style: t.displaySmall?.copyWith(fontWeight: FontWeight.w900), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text('O diário do torcedor.\nE a prova de quem é pé-frio.', style: t.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('“Quando você assiste, o Corinthians vence 31% das vezes. Quando você não assiste, 54%. Índice Pé-Frio: −23.”',
                    style: t.bodyMedium?.copyWith(fontStyle: FontStyle.italic), textAlign: TextAlign.center),
              ),
            ),
            const Spacer(),
            FilledButton.icon(onPressed: _busy ? null : () => _run(auth.signInGoogle), icon: const Icon(Icons.login), label: const Text('Entrar com Google')),
            if (AuthNotifier.appleAvailable) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: _busy ? null : () => _run(auth.signInApple), icon: const Icon(Icons.apple), label: const Text('Entrar com Apple')),
            ],
            if (Config.devLogin) ...[
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(controller: _dev, decoration: const InputDecoration(labelText: 'Login de desenvolvimento', isDense: true))),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: _busy ? null : () => _run(() => auth.signInDev(_dev.text.trim())), child: const Text('Entrar')),
              ]),
            ],
            const SizedBox(height: 16),
            Text('Ao entrar, você confirma ter 13 anos ou mais e concorda com os Termos e a Política de Privacidade.', style: t.bodySmall, textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}
