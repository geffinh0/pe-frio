import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/models.dart';
import '../core/pe_frio.dart';
import '../widgets/common.dart';

class RankingsScreen extends ConsumerWidget {
  const RankingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(title: const Text('Rankings'), bottom: const TabBar(isScrollable: true, tabs: [Tab(text: 'Pé-frio'), Tab(text: 'Do clube'), Tab(text: 'Bolão'), Tab(text: 'Jogadores')])),
          body: const TabBarView(children: [
            _PeFrioList(scope: 'friends', empty: 'Siga amigos e registre jogos. Só entra no ranking quem tem pelo menos 5 jogos vistos e 5 não vistos.'),
            _PeFrioList(scope: 'team', empty: 'Ninguém do seu clube tem amostra suficiente ainda.'),
            _BolaoList(),
            _PlayersList(),
          ]),
        ),
      );
}

class _PeFrioList extends ConsumerStatefulWidget {
  const _PeFrioList({required this.scope, required this.empty});
  final String scope, empty;
  @override
  ConsumerState<_PeFrioList> createState() => _PeFrioListState();
}

class _PeFrioListState extends ConsumerState<_PeFrioList> {
  String _metric = 'total';
  static const _labels = {'total': 'Geral', 'presenca': '👀 Assistindo', 'palpite': '🎯 Palpitando'};

  @override
  Widget build(BuildContext context) {
    final path = '/rankings/pe-frio?scope=${widget.scope}&metric=$_metric';
    final data = ref.watch(getProvider(path));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(getProvider(path)),
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(spacing: 8, children: [
            for (final e in _labels.entries) ChoiceChip(label: Text(e.value), selected: _metric == e.key, onSelected: (_) => setState(() => _metric = e.key)),
          ]),
        ),
        AsyncView<dynamic>(data, onRetry: () => ref.invalidate(getProvider(path)), builder: (d) {
          final rows = (d as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          if (rows.isEmpty) return Padding(padding: const EdgeInsets.only(top: 64), child: EmptyState(widget.empty, icon: Icons.ac_unit));
          return Column(children: [
            const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('Quem dá mais azar (registros tardios ficam de fora).')),
            for (var i = 0; i < rows.length; i++)
              ListTile(
                onTap: () => context.push('/u/${rows[i]['username']}'),
                leading: SizedBox(width: 72, child: Row(children: [SizedBox(width: 24, child: Text('${i + 1}º')), Avatar(UserLite.from(rows[i]), size: 36)])),
                title: Text(UserLite.from(rows[i]).name),
                subtitle: Text('${rows[i]['team']} · assistindo ${rows[i]['presenca'] == null ? '—' : signed(rows[i]['presenca'] as int)} · palpitando ${rows[i]['palpite'] == null ? '—' : signed(rows[i]['palpite'] as int)}'),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(signed(rows[i]['indice'] as int), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                  Text(verdictFor(rows[i]['indice'] as int).emoji),
                ]),
              ),
          ]);
        }),
      ]),
    );
  }
}

/// Bolão: quem mais pontua com palpites (placar exato 5, resultado 3).
class _BolaoList extends ConsumerStatefulWidget {
  const _BolaoList();
  @override
  ConsumerState<_BolaoList> createState() => _BolaoListState();
}

class _BolaoListState extends ConsumerState<_BolaoList> {
  String _scope = 'friends';
  static const _labels = {'friends': 'Amigos', 'team': 'Do clube', 'global': 'Geral'};

  @override
  Widget build(BuildContext context) {
    final path = '/rankings/bolao?scope=$_scope';
    final data = ref.watch(getProvider(path));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(getProvider(path)),
      child: ListView(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(spacing: 8, children: [
            for (final e in _labels.entries) ChoiceChip(label: Text(e.value), selected: _scope == e.key, onSelected: (_) => setState(() => _scope = e.key)),
          ]),
        ),
        AsyncView<dynamic>(data, onRetry: () => ref.invalidate(getProvider(path)), builder: (d) {
          final rows = (d as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          if (rows.isEmpty) return const Padding(padding: EdgeInsets.only(top: 64), child: EmptyState('Ninguém palpitou ainda. Palpite no próximo jogo!', icon: Icons.sports_score));
          return Column(children: [
            for (var i = 0; i < rows.length; i++)
              ListTile(
                onTap: () => context.push('/u/${rows[i]['username']}'),
                leading: SizedBox(width: 72, child: Row(children: [SizedBox(width: 24, child: Text('${i + 1}º')), Avatar(UserLite.from(rows[i]), size: 36)])),
                title: Text(UserLite.from(rows[i]).name),
                subtitle: Text('${rows[i]['exatos']} na mosca · ${rows[i]['acertos']} resultados · ${rows[i]['palpites']} palpites'),
                trailing: Text('${rows[i]['pontos']} pts', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              ),
          ]);
        }),
      ]),
    );
  }
}

class _PlayersList extends ConsumerWidget {
  const _PlayersList();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(getProvider('/rankings/players'));
    return AsyncView<dynamic>(data, onRetry: () => ref.invalidate(getProvider('/rankings/players')), builder: (d) {
      final m = Map<String, dynamic>.from(d as Map);
      final ps = (m['players'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (ps.isEmpty) return const EmptyState('Ainda não há notas suficientes de jogadores nesta rodada.');
      return ListView(children: [
        Padding(padding: const EdgeInsets.all(16), child: Text('Melhores da rodada ${m['matchday']}', style: Theme.of(context).textTheme.titleMedium)),
        for (var i = 0; i < ps.length; i++)
          ListTile(
            onTap: () => context.push('/match/${ps[i]['match_id']}'),
            leading: CircleAvatar(child: Text('${i + 1}')),
            title: Text(ps[i]['name'] as String),
            subtitle: Text('${ps[i]['team']} · ${ps[i]['votes']} votos'),
            trailing: Text((ps[i]['avg_score'] as num).toStringAsFixed(1), style: Theme.of(context).textTheme.titleLarge),
          ),
      ]);
    });
  }
}
