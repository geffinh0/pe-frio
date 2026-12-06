import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/auth.dart';
import '../core/config.dart';
import 'package:go_router/go_router.dart';
import '../widgets/common.dart';

/// Entrada padrão: e-mail e senha (entrar ou criar conta). Google e Apple ficam como alternativa.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _dev = TextEditingController(text: 'dev');
  bool _create = false, _busy = false, _hide = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _dev.dispose();
    super.dispose();
  }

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

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    _run(() => ref.read(authProvider.notifier).signInEmail(_email.text, _password.text, create: _create));
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.read(authProvider.notifier);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(padding: const EdgeInsets.all(24), shrinkWrap: true, children: [
              Text('⚽ ${Config.appName}', style: t.displaySmall?.copyWith(fontWeight: FontWeight.w900), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text('O diário do torcedor.\nE a prova de quem é pé-frio.', style: t.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              Form(
                key: _form,
                child: Column(children: [
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'E-mail'),
                    validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Digite um e-mail válido.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: _hide,
                    autofillHints: [_create ? AutofillHints.newPassword : AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Senha',
                      helperText: _create ? 'Mínimo de 8 caracteres.' : null,
                      suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _hide = !_hide)),
                    ),
                    validator: (v) => (v ?? '').length >= 8 ? null : 'A senha precisa ter pelo menos 8 caracteres.',
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _busy ? null : _submit, child: Text(_create ? 'Criar conta' : 'Entrar')),
              if (!_create) TextButton(onPressed: _busy ? null : () => context.push('/recover'), child: const Text('Esqueci a senha')),
              TextButton(
                onPressed: _busy ? null : () => setState(() => _create = !_create),
                child: Text(_create ? 'Já tenho conta. Entrar' : 'Ainda não tenho conta. Criar'),
              ),
              const SizedBox(height: 8),
              Row(children: [const Expanded(child: Divider()), Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('ou', style: t.bodySmall)), const Expanded(child: Divider())]),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: _busy ? null : () => _run(auth.signInGoogle), icon: const Icon(Icons.login), label: const Text('Continuar com Google')),
              if (AuthNotifier.appleAvailable) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(onPressed: _busy ? null : () => _run(auth.signInApple), icon: const Icon(Icons.apple), label: const Text('Continuar com Apple')),
              ],
              if (Config.devLogin) ...[
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: TextField(controller: _dev, decoration: const InputDecoration(labelText: 'Login de desenvolvimento', isDense: true))),
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: _busy ? null : () => _run(() => auth.signInDev(_dev.text.trim())), child: const Text('Entrar')),
                ]),
              ],
              const SizedBox(height: 16),
              Text('Ao continuar, você confirma ter 13 anos ou mais e concorda com os Termos e a Política de Privacidade.', style: t.bodySmall, textAlign: TextAlign.center),
            ]),
          ),
        ),
      ),
    );
  }
}
