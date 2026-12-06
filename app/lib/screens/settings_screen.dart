import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api.dart';
import '../core/auth.dart';
import '../core/config.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import '../widgets/paged_logs.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _name = TextEditingController();
  final _bio = TextEditingController();
  bool _loaded = false, _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _guard(Future<void> Function() f, {String? ok}) async {
    setState(() => _busy = true);
    try {
      await f();
      if (ok != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _guard(() async {
        await ref.read(apiProvider).patch('/me', {
          'display_name': _name.text.trim().isEmpty ? null : _name.text.trim(),
          'bio': _bio.text.trim().isEmpty ? null : _bio.text.trim(),
        });
        await ref.read(authProvider.notifier).reload();
        ref.read(feedVersionProvider.notifier).state++;
      }, ok: 'Perfil salvo');

  Future<void> _avatar() => _guard(() async {
        final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 85);
        if (x == null) return;
        final ct = x.path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
        await ref.read(apiProvider).postBytes('/me/avatar', await x.readAsBytes(), ct);
        await ref.read(authProvider.notifier).reload();
      }, ok: 'Foto atualizada');

  Future<String?> _askPassword(String title, {bool two = false}) async {
    final cur = TextEditingController(), next = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: cur, obscureText: true, decoration: const InputDecoration(labelText: 'Senha atual')),
          if (two) TextField(controller: next, obscureText: true, decoration: const InputDecoration(labelText: 'Nova senha (mín. 8)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmar')),
        ],
      ),
    );
    final r = ok == true ? (two ? '${cur.text}\u0000${next.text}' : cur.text) : null;
    cur.dispose();
    next.dispose();
    return r;
  }

  Future<void> _changePassword() async {
    final r = await _askPassword('Trocar senha', two: true);
    if (r == null) return;
    final parts = r.split('\u0000');
    await _guard(() => ref.read(authProvider.notifier).changePassword(parts[0], parts[1]), ok: 'Senha alterada. Os outros aparelhos foram desconectados.');
  }

  Future<void> _newCode() async {
    final r = await _askPassword('Gerar novo código de recuperação');
    if (r == null) return;
    await _guard(() => ref.read(authProvider.notifier).newRecoveryCode(r));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Excluir conta?'),
        content: const Text('Isso apaga seu perfil, seu diário, resenhas, curtidas e comentários. Não dá para desfazer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(context, true), child: const Text('Excluir tudo')),
        ],
      ),
    );
    if (ok != true) return;
    await _guard(() async {
      await ref.read(apiProvider).delete('/me');
      await ref.read(authProvider.notifier).signOut();
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).value;
    if (me != null && !_loaded) {
      _name.text = (me['display_name'] as String?) ?? '';
      _bio.text = (me['bio'] as String?) ?? '';
      _loaded = true;
    }
    final blocks = ref.watch(getProvider('/blocks'));
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_busy) const LinearProgressIndicator(),
        if (me != null) Center(child: GestureDetector(onTap: _busy ? null : _avatar, child: Stack(children: [Avatar(UserLite.from(me), size: 88), const Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 14, child: Icon(Icons.edit, size: 14)))]))),
        const SizedBox(height: 16),
        TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'Nome')),
        const SizedBox(height: 8),
        TextField(controller: _bio, maxLength: 160, maxLines: 2, decoration: const InputDecoration(labelText: 'Bio')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Salvar perfil')),
        const Divider(height: 40),
        Text('Bloqueados e silenciados', style: Theme.of(context).textTheme.titleMedium),
        AsyncView<dynamic>(blocks, builder: (d) {
          final bs = (d as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          if (bs.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Ninguém.'));
          return Column(children: [
            for (final b in bs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Avatar(UserLite.from(b)),
                title: Text('@${b['username']}'),
                subtitle: Text(b['muted_only'] == true ? 'Silenciado' : 'Bloqueado'),
                trailing: TextButton(
                  onPressed: () async {
                    await ref.read(apiProvider).delete('/blocks/${b['username']}');
                    ref.invalidate(getProvider('/blocks'));
                    ref.read(feedVersionProvider.notifier).state++;
                  },
                  child: const Text('Desfazer'),
                ),
              ),
          ]);
        }),
        const Divider(height: 40),
        Text('Segurança', style: Theme.of(context).textTheme.titleMedium),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.lock_outline), title: const Text('Trocar senha'), onTap: _busy ? null : _changePassword),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.key),
          title: const Text('Gerar novo código de recuperação'),
          subtitle: const Text('Sem e-mail, é o código que recupera sua conta. O antigo deixa de valer.'),
          onTap: _busy ? null : _newCode,
        ),
        const Divider(height: 40),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.privacy_tip_outlined), title: const Text('Política de privacidade'), onTap: () => launchUrl(Uri.parse(Config.privacyUrl), mode: LaunchMode.externalApplication)),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.logout), title: const Text('Sair'), onTap: () => ref.read(authProvider.notifier).signOut()),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.delete_forever, color: Colors.red), title: const Text('Excluir minha conta', style: TextStyle(color: Colors.red)), onTap: _busy ? null : _delete),
      ]),
    );
  }
}
