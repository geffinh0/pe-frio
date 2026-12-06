import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import '../widgets/prediction_sheet.dart';

class GamesScreen extends ConsumerStatefulWidget {
  const GamesScreen({super.key});
  @override
  ConsumerState<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends ConsumerState<GamesScreen> {
  int? _comp;
  int? _day;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final api = ref.read(apiProvider);
      final comps = await api.get('/competitions') as List;
      if (comps.isEmpty) return setState(() => _comp = -1);
      final id = (comps.first as Map)['id'] as int;
      final last = await api.get('/matches', query: {'competition_id': id, 'status': 'finished', 'limit': 1}) as List;
      final day = last.isEmpty ? 1 : (((last.first as Map)['match'] as Map)['matchday'] as int? ?? 1);
      if (mounted) setState(() { _comp = id; _day = day; });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Scaffold(appBar: AppBar(title: const Text('Jogos')), body: AsyncView<void>(AsyncError(_error!, StackTrace.empty), builder: (_) => const SizedBox(), onRetry: () { setState(() => _error = null); _init(); }));
    if (_comp == null) return Scaffold(appBar: AppBar(title: const Text('Jogos')), body: const Center(child: CircularProgressIndicator()));
    if (_comp == -1) return Scaffold(appBar: AppBar(title: const Text('Jogos')), body: const EmptyState('Nenhum campeonato sincronizado ainda.'));
    final list = ref.watch(getProvider('/matches?competition_id=$_comp&matchday=$_day&limit=50'));
    return Scaffold(
      appBar: AppBar(title: const Text('Jogos')),
      body: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: (_day ?? 1) > 1 ? () => setState(() => _day = _day! - 1) : null),
          Text('Rodada $_day', style: Theme.of(context).textTheme.titleMedium),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: (_day ?? 1) < 38 ? () => setState(() => _day = _day! + 1) : null),
        ]),
        Expanded(
          child: AsyncView<dynamic>(list, onRetry: () => ref.invalidate(getProvider('/matches?competition_id=$_comp&matchday=$_day&limit=50')), builder: (data) {
            final rows = (data as List).map((e) => Map<String, dynamic>.from(e as Map)).toList()
              ..sort((a, b) => DateTime.parse((a['match'] as Map)['kickoff_at'] as String).compareTo(DateTime.parse((b['match'] as Map)['kickoff_at'] as String)));
            if (rows.isEmpty) return const EmptyState('Sem jogos nesta rodada.');
            return ListView(children: [
              for (final r in rows) _tile(context, MatchInfo.from(Map<String, dynamic>.from(r['match'] as Map)), r['my_log_id'] != null, (r['friends_watched'] as num?)?.toInt() ?? 0, Prediction.maybe(r['my_prediction'])),
            ]);
          }),
        ),
      ]),
    );
  }

  Widget _tile(BuildContext context, MatchInfo m, bool seen, int friends, Prediction? pred) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: ListTile(
          onTap: () => context.push('/match/${m.id}'),
          leading: TeamBadge(m.home, size: 34),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (m.canPredict) IconButton(
              tooltip: pred == null ? 'Palpitar' : 'Editar palpite',
              icon: Icon(pred == null ? Icons.sports_score : Icons.edit_note),
              onPressed: () async {
                if (await showPredictionSheet(context, match: m, current: pred)) ref.invalidate(getProvider('/matches?competition_id=$_comp&matchday=$_day&limit=50'));
              },
            ),
            TeamBadge(m.away, size: 34),
          ]),
          title: Text('${m.home.shortName}  ${m.started ? m.score : 'x'}  ${m.away.shortName}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(
            '${m.status == 'live' ? '🔴 ao vivo' : shortDate(m.kickoff)}${seen ? ' · ✅ você viu' : ''}${pred == null ? '' : ' · 🎯 ${pred.describe(m)}${pred.points == null ? '' : ' (+${pred.points})'}'}${friends > 0 ? ' · $friends amigo${friends > 1 ? 's' : ''} viram' : ''}',
            textAlign: TextAlign.center,
          ),
        ),
      );
}
