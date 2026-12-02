import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api.dart';
import '../core/models.dart';
import '../widgets/common.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _c = TextEditingController();
  Timer? _debounce;
  Json? _res;
  bool _loading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (v.trim().length < 2) return setState(() => _res = null);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _loading = true);
      try {
        final r = Map<String, dynamic>.from(await ref.read(apiProvider).get('/search', query: {'q': v.trim()}) as Map);
        if (mounted && _c.text.trim() == v.trim()) setState(() => _res = r);
      } catch (e) {
        if (mounted) showError(context, e);
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final users = (_res?['users'] as List?) ?? [];
    final teams = (_res?['teams'] as List?) ?? [];
    final matches = (_res?['matches'] as List?) ?? [];
    return Scaffold(
      appBar: AppBar(title: TextField(controller: _c, autofocus: true, onChanged: _onChanged, decoration: const InputDecoration(hintText: 'Torcedores, clubes e jogos', border: InputBorder.none))),
      body: _res == null
          ? EmptyState(_loading ? 'Buscando...' : 'Digite pelo menos 2 letras.', icon: Icons.search)
          : ListView(children: [
              if (users.isNotEmpty) const _Section('Torcedores'),
              for (final u in users) ListTile(leading: Avatar(UserLite.from(Map<String, dynamic>.from(u as Map))), title: Text(UserLite.from(Map<String, dynamic>.from(u)).name), subtitle: Text('@${u['username']}'), onTap: () => context.push('/u/${u['username']}')),
              if (teams.isNotEmpty) const _Section('Clubes'),
              for (final t in teams) ListTile(leading: TeamBadge(Team.from(Map<String, dynamic>.from(t as Map)), size: 32), title: Text(t['name'] as String)),
              if (matches.isNotEmpty) const _Section('Jogos'),
              for (final r in matches) ...[
                Builder(builder: (_) {
                  final m = MatchInfo.from(Map<String, dynamic>.from((r as Map)['match'] as Map));
                  return ListTile(title: Text('${m.home.shortName}  ${m.score}  ${m.away.shortName}'), subtitle: Text('${m.competition} · ${shortDate(m.kickoff)}'), onTap: () => context.push('/match/${m.id}'));
                }),
              ],
              if (users.isEmpty && teams.isEmpty && matches.isEmpty) const EmptyState('Nada encontrado.'),
            ]),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(t, style: Theme.of(context).textTheme.titleSmall));
}
