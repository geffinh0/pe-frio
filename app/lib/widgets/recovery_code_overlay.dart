import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/auth.dart';

/// Tela cheia que mostra o código de recuperação UMA vez. Sem SMTP, é ele que permite redefinir a senha.
/// Só fecha depois que a pessoa marca que anotou.
class RecoveryCodeOverlay extends ConsumerStatefulWidget {
  const RecoveryCodeOverlay({super.key, required this.code});
  final String code;
  @override
  ConsumerState<RecoveryCodeOverlay> createState() => _RecoveryCodeOverlayState();
}

class _RecoveryCodeOverlayState extends ConsumerState<RecoveryCodeOverlay> {
  bool _saved = false, _copied = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Material(
      color: Theme.of(context).colorScheme.scrim.withValues(alpha: .6),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('🔑 Guarde seu código de recuperação', style: t.titleLarge, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    Text(
                      'O Pé-Frio não envia e-mail. Se você esquecer a senha, este código é a única forma de recuperar a conta. '
                      'Ele aparece só agora. Anote em um lugar seguro (ou salve no gerenciador de senhas).',
                      style: t.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                      child: SelectableText(widget.code, textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(fontFamily: 'monospace', fontWeight: FontWeight.w800, letterSpacing: 1)),
                    ),
                    TextButton.icon(
                      icon: Icon(_copied ? Icons.check : Icons.copy, size: 18),
                      label: Text(_copied ? 'Copiado' : 'Copiar código'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: widget.code));
                        if (mounted) setState(() => _copied = true);
                      },
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _saved,
                      onChanged: (v) => setState(() => _saved = v ?? false),
                      title: const Text('Anotei o código em lugar seguro'),
                    ),
                    FilledButton(
                      onPressed: _saved ? () => ref.read(pendingRecoveryCodeProvider.notifier).state = null : null,
                      child: const Text('Continuar'),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
