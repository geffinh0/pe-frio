import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import '../widgets/paged_logs.dart';
import '../widgets/prediction_sheet.dart';
import 'register.dart';

final unreadProvider = FutureProvider.autoDispose<int>((ref) async {
  final r = await ref.read(apiProvider).get('/notifications', query: {'limit': 1}) as Map;
  return r['unread_count'] as int;
});

final currentMatchProvider = FutureProvider.autoDispose<Json?>((ref) async {
  ref.watch(feedVersionProvider);
  final r = await ref.read(apiProvider).get('/matches/current');
  return r == null || r == '' ? null : Map<String, dynamic>.from(r as Map);
});

/// Próximo jogo do seu time, ainda aberto para palpite.
final nextMatchProvider = FutureProvider.autoDispose<Json?>((ref) async {
  ref.watch(feedVersionProvider);
  final r = await ref.read(apiProvider).get('/matches/next');
  return r == null || r == '' ? null : Map<String, dynamic>.from(r as Map);
});

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadProvider).value ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('⚽ Pé-Frio', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(icon: const Icon(Icons.search), onPressed: () => context.push('/search')),
          IconButton(
            icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_outlined)),
            onPressed: () async {
              await context.push('/notifications');
              ref.invalidate(unreadProvider);
            },
          ),
        ],
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Seguindo'), Tab(text: 'Em alta')]),
      ),
      body: Column(children: [
        const _CurrentMatchCard(),
        const _NextMatchCard(),
        Expanded(
          child: TabBarView(controller: _tabs, children: [
            PagedLogs(
              path: '/feed',
              query: const {'tab': 'following'},
              emptyText: 'Seu feed está vazio. Siga torcedores ou registre um jogo!',
              // quem ainda não segue ninguém cai direto no "Em alta" do próprio clube
              onLoaded: (first) {
                if (first['follows_anyone'] == false && (first['items'] as List).isEmpty) _tabs.animateTo(1);
              },
            ),
            const PagedLogs(path: '/feed', query: {'tab': 'hot'}, emptyText: 'Ainda não há resenhas em alta do seu clube esta semana.'),
          ]),
        ),
      ]),
    );
  }
}

/// Próximo jogo do seu time com o botão "Palpitar".
class _NextMatchCard extends ConsumerWidget {
  const _NextMatchCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nx = ref.watch(nextMatchProvider).value;
    if (nx == null) return const SizedBox.shrink();
    final m = MatchInfo.from(Map<String, dynamic>.from(nx['match'] as Map));
    final p = Prediction.maybe(nx['my_prediction']);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: InkWell(
              onTap: () => context.push('/match/${m.id}'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                MatchScoreRow(m),
                const SizedBox(height: 4),
                Text(p == null ? 'Próximo jogo · ${shortDate(m.kickoff)}' : '🎯 Seu palpite: ${p.describe(m)}', style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ),
          const SizedBox(width: 12),
          p == null
              ? FilledButton(onPressed: () => showPredictionSheet(context, match: m), child: const Text('Palpitar'))
              : OutlinedButton(onPressed: () => showPredictionSheet(context, match: m, current: p), child: const Text('Editar')),
        ]),
      ),
    );
  }
}

/// Topo do Início: o jogo do seu time que acabou ou está rolando, com o botão "Eu vi".
class _CurrentMatchCard extends ConsumerWidget {
  const _CurrentMatchCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cur = ref.watch(currentMatchProvider).value;
    if (cur == null) return const SizedBox.shrink();
    final m = MatchInfo.from(Map<String, dynamic>.from(cur['match'] as Map));
    final done = cur['my_log_id'] != null;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(child: InkWell(onTap: () => context.push('/match/${m.id}'), child: MatchScoreRow(m))),
          const SizedBox(width: 12),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text(m.status == 'live' ? '🔴 Ao vivo' : 'Encerrado', style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 4),
            done
                ? OutlinedButton(onPressed: () => showRegisterSheet(context, match: m), child: const Text('Editar'))
                : FilledButton(onPressed: () => showRegisterSheet(context, match: m), child: const Text('Eu vi')),
          ]),
        ]),
      ),
    );
  }
}
