import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../core/api.dart';
import '../core/auth.dart';
import '../core/models.dart';
import '../widgets/common.dart';

/// 3 passos: perfil + clube → "quais jogos você viu?" → sugestões de quem seguir.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  bool _busy = false;
  final _username = TextEditingController();
  final _name = TextEditingController();
  int? _teamId;
  List<Team> _teams = [];
  final _picked = <int>{};
  final _followed = <String>{};

  @override
  void initState() {
    super.initState();
    ref.read(apiProvider).get('/teams').then((v) {
      if (mounted) setState(() => _teams = (v as List).map((e) => Team.from(Map<String, dynamic>.from(e as Map))).toList());
    }).catchError((e) {
      if (mounted) showError(context, e);
    });
  }

  Future<void> _guard(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) showError(context, e is ApiException && e.status == 409 ? ApiException('Esse @usuário já existe. Escolha outro.') : e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAvatar() => _guard(() async {
        final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 85);
        if (x == null) return;
        final bytes = await x.readAsBytes();
        final ct = x.path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
        await ref.read(apiProvider).postBytes('/me/avatar', bytes, ct);
      });

  Future<void> _saveProfile() => _guard(() async {
        final u = _username.text.trim().toLowerCase();
        if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u)) throw ApiException('Use 3 a 20 letras minúsculas, números ou _ no @usuário.');
        if (_teamId == null) throw ApiException('Escolha o seu clube do coração.');
        await ref.read(apiProvider).patch('/me', {'username': u, 'display_name': _name.text.trim().isEmpty ? null : _name.text.trim(), 'favorite_team_id': _teamId});
        setState(() => _step = 1);
      });

  Future<void> _import() => _guard(() async {
        if (_picked.isNotEmpty) await ref.read(apiProvider).post('/logs/import', {'match_ids': _picked.toList()});
        setState(() => _step = 2);
      });

  Future<void> _finish() => _guard(() async {
        await ref.read(authProvider.notifier).reload(); // needs_onboarding vira false e o router leva ao Início
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Bem-vindo! (${_step + 1}/3)')),
      body: SafeArea(
        child: Column(children: [
          if (_busy) const LinearProgressIndicator(),
          Expanded(child: switch (_step) { 0 => _profile(), 1 => _games(), _ => _follow() }),
        ]),
      ),
    );
  }

  Widget _profile() => ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: GestureDetector(onTap: _busy ? null : _pickAvatar, child: const CircleAvatar(radius: 40, child: Icon(Icons.add_a_photo_outlined)))),
        const SizedBox(height: 4),
        const Center(child: Text('Foto (opcional)')),
        const SizedBox(height: 16),
        TextField(controller: _username, autocorrect: false, decoration: const InputDecoration(labelText: '@usuário', prefixText: '@')),
        const SizedBox(height: 12),
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nome (opcional)')),
        const SizedBox(height: 16),
        Text('Seu clube do coração', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_teams.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Text('Nenhum clube cadastrado ainda. O servidor precisa sincronizar o calendário da temporada primeiro.'))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in _teams)
              ChoiceChip(avatar: TeamBadge(t, size: 22), label: Text(t.name), selected: _teamId == t.id, onSelected: (_) => setState(() => _teamId = t.id)),
          ]),
        const SizedBox(height: 24),
        FilledButton(onPressed: _busy ? null : _saveProfile, child: const Text('Continuar')),
      ]);

  Widget _games() {
    final list = ref.watch(getProvider('/matches?team_id=$_teamId&status=finished&limit=60'));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Marque os jogos desta temporada que você viu. Seu Índice Pé-Frio já aparece no primeiro dia.', style: Theme.of(context).textTheme.bodyLarge),
      ),
      Expanded(
        child: AsyncView<dynamic>(list, builder: (data) {
          final ms = (data as List).map((e) => MatchInfo.from(Map<String, dynamic>.from((e as Map)['match'] as Map))).toList();
          if (ms.isEmpty) return const EmptyState('Ainda não há jogos terminados do seu time.');
          return ListView(children: [
            for (final m in ms)
              CheckboxListTile(
                value: _picked.contains(m.id),
                onChanged: (v) => setState(() => v == true ? _picked.add(m.id) : _picked.remove(m.id)),
                title: Text('${m.home.shortName}  ${m.score}  ${m.away.shortName}'),
                subtitle: Text('${m.competition} · ${shortDate(m.kickoff)}'),
              ),
          ]);
        }),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Expanded(child: OutlinedButton(onPressed: _busy ? null : () => setState(() => _step = 2), child: const Text('Pular'))),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(onPressed: _busy ? null : _import, child: Text('Importar (${_picked.length})'))),
        ]),
      ),
    ]);
  }

  Widget _follow() {
    final list = ref.watch(getProvider('/suggestions'));
    return Column(children: [
      Padding(padding: const EdgeInsets.all(16), child: Text('Torcedores do seu clube', style: Theme.of(context).textTheme.titleLarge)),
      Expanded(
        child: AsyncView<dynamic>(list, builder: (data) {
          final us = (data as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          if (us.isEmpty) return const EmptyState('Ainda não há outros torcedores do seu clube. Convide seus amigos!');
          return ListView(children: [
            for (final u in us)
              ListTile(
                leading: Avatar(UserLite.from(u)),
                title: Text(UserLite.from(u).name),
                subtitle: Text('@${u['username']} · ${u['followers_count']} seguidores'),
                trailing: FilledButton.tonal(
                  onPressed: () async {
                    final name = u['username'] as String;
                    final was = _followed.contains(name);
                    try {
                      was ? await ref.read(apiProvider).delete('/users/$name/follow') : await ref.read(apiProvider).put('/users/$name/follow');
                      setState(() => was ? _followed.remove(name) : _followed.add(name));
                    } catch (e) {
                      if (mounted) showError(context, e);
                    }
                  },
                  child: Text(_followed.contains(u['username']) ? 'Seguindo' : 'Seguir'),
                ),
              ),
          ]);
        }),
      ),
      Padding(padding: const EdgeInsets.all(16), child: SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _finish, child: const Text('Começar')))),
    ]);
  }
}
