import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/auth.dart';
import '../widgets/common.dart';

/// "Esqueci a senha" sem e-mail: e-mail + código de recuperação (guardado no cadastro) + nova senha.
class RecoverScreen extends ConsumerStatefulWidget {
  const RecoverScreen({super.key});
  @override
  ConsumerState<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends ConsumerState<RecoverScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _hide = true;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      // sucesso: entra na conta e mostra o NOVO código (o usado deixa de valer)
      await ref.read(authProvider.notifier).recover(_email.text, _code.text, _password.text);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Recuperar conta')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: ListView(padding: const EdgeInsets.all(24), shrinkWrap: true, children: [
                  Text('Use o código de recuperação que apareceu quando você criou a conta (formato XXXX-XXXX-XXXX-XXXX).', style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'E-mail'),
                    validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Digite um e-mail válido.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Código de recuperação'),
                    validator: (v) => (v ?? '').replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length >= 16 ? null : 'O código tem 16 letras e números.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: _hide,
                    decoration: InputDecoration(
                      labelText: 'Nova senha',
                      helperText: 'Mínimo de 8 caracteres.',
                      suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _hide = !_hide)),
                    ),
                    validator: (v) => (v ?? '').length >= 8 ? null : 'A senha precisa ter pelo menos 8 caracteres.',
                  ),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _busy ? null : _submit, child: const Text('Redefinir senha')),
                  const SizedBox(height: 16),
                  Text('Perdeu o código também? Fale com o suporte do Pé-Frio: ele pode gerar um novo para você.', style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
        ),
      );
}
