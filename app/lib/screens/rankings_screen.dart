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
        length: 3,
        child: Scaffold(
          appBar: AppBar(title: const Text('Rankings'), bottom: const TabBar(tabs: [Tab(text: 'Amigos'), Tab(text: 'Do clube'), Tab(text: 'Jogadores')])),
          body: const TabBarView(children: [
            _PeFrioList(scope: 'friends', empty: 'Siga amigos e registre jogos. Só entra no ranking quem tem pelo menos 5 jogos vistos e 5 não vistos.'),
            _PeFrioList(scope: 'team', empty: 'Ninguém do seu clube tem amostra suficiente ainda.'),
            _PlayersList(),
          ]),
        ),
      );
}

class _PeFrioList extends ConsumerWidget {
  const _PeFrioList({required this.scope, required this.empty});
  final String scope, empty;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(getProvider('/rankings/pe-frio?scope=$scope'));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(getProvider('/rankings/pe-frio?scope=$scope')),
      child: AsyncView<dynamic>(data, onRetry: () => ref.invalidate(getProvider('/rankings/pe-frio?scope=$scope')), builder: (d) {
        final rows = (d as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (rows.isEmpty) return ListView(children: [Padding(padding: const EdgeInsets.only(top: 64), child: EmptyState(empty, icon: Icons.ac_unit))]);
        return ListView(children: [
          const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('Quem dá mais azar (registros tardios ficam de fora).')),
          for (var i = 0; i < rows.length; i++)
            ListTile(
              onTap: () => context.push('/u/${rows[i]['username']}'),
              leading: SizedBox(width: 72, child: Row(children: [SizedBox(width: 24, child: Text('${i + 1}º')), Avatar(UserLite.from(rows[i]), size: 36)])),
              title: Text(UserLite.from(rows[i]).name),
              subtitle: Text('${rows[i]['team']} · ${rows[i]['jogos_viu']} jogos vistos'),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(signed(rows[i]['indice'] as int), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                Text(verdictFor(rows[i]['indice'] as int).emoji),
              ]),
            ),
        ]);
      }),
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
