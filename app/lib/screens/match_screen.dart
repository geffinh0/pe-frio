import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import '../widgets/log_card.dart';
import '../widgets/paged_logs.dart';
import '../widgets/prediction_sheet.dart';
import 'register.dart';

class MatchScreen extends ConsumerWidget {
  const MatchScreen(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(feedVersionProvider);
    final page = ref.watch(getProvider('/matches/$id'));
    return Scaffold(
      appBar: AppBar(title: const Text('Jogo')),
      body: AsyncView<dynamic>(page, onRetry: () => ref.invalidate(getProvider('/matches/$id')), builder: (data) {
        final j = Map<String, dynamic>.from(data as Map);
        final m = MatchInfo.from(Map<String, dynamic>.from(j['match'] as Map));
        final t = Theme.of(context).textTheme;
        final avg = (j['avg_rating'] as num?)?.toDouble();
        final boletim = (j['boletim'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final friends = (j['friends'] as List).map((e) => UserLite.from(Map<String, dynamic>.from(e as Map))).toList();
        final reviews = (j['reviews'] as List).map((e) => LogItem.from(Map<String, dynamic>.from(e as Map))).toList();
        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(padding: const EdgeInsets.all(16), child: MatchScoreRow(m, big: true)),
          Center(child: Text('${m.competition}${m.matchday != null ? ' · Rodada ${m.matchday}' : ''} · ${shortDate(m.kickoff)}', style: t.bodySmall)),
          const SizedBox(height: 12),
          if (m.started)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FilledButton.icon(
                onPressed: () async {
                  await showRegisterSheet(context, match: m);
                  ref.invalidate(getProvider('/matches/$id'));
                },
                icon: const Icon(Icons.visibility),
                label: Text(j['my_log'] == null ? 'Eu vi' : 'Editar meu registro'),
              ),
            ),
          _predictionSection(context, ref, m, j),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Column(children: [
                Text(avg == null ? '—' : avg.toStringAsFixed(1), style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                Stars(avg, size: 18),
                Text('nota da torcida · ${j['logs']} registro${j['logs'] == 1 ? '' : 's'}', style: t.bodySmall),
              ]),
            ]),
          ),
          if (j['craque'] != null || j['bagre'] != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                if (j['craque'] != null) Expanded(child: _award(context, '🌟 Craque da torcida', j['craque'] as Map)),
                if (j['craque'] != null && j['bagre'] != null) const SizedBox(width: 8),
                if (j['bagre'] != null) Expanded(child: _award(context, '🐟 Bagre da torcida', j['bagre'] as Map)),
              ]),
            ),
          if (friends.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.fromLTRB(16, 20, 16, 8), child: Text('Amigos que viram', style: t.titleMedium)),
            SizedBox(
              height: 64,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (final f in friends) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: GestureDetector(onTap: () => context.push('/u/${f.username}'), child: Column(children: [Avatar(f, size: 40), Text('@${f.username}', style: t.labelSmall)]))),
              ]),
            ),
          ],
          if (boletim.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.fromLTRB(16, 20, 16, 4), child: Text('Boletim dos jogadores', style: t.titleMedium)),
            for (final p in boletim)
              ListTile(
                dense: true,
                title: Text('${p['name']}${p['role'] == 'tecnico' ? ' (técnico)' : ''}'),
                subtitle: Text('${p['position'] ?? ''}${p['role'] == 'reserva' ? ' · reserva' : ''}'),
                trailing: Text((p['votes'] as int) > 0 ? '${(p['avg_score'] as num).toStringAsFixed(1)}  (${p['votes']})' : '—', style: t.titleSmall),
              ),
          ],
          if (reviews.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.fromLTRB(16, 20, 16, 4), child: Text('Melhores resenhas', style: t.titleMedium)),
            for (final r in reviews) LogCard(r),
          ],
        ]);
      }),
    );
  }

  Widget _award(BuildContext context, String title, Map p) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Text(title, style: Theme.of(context).textTheme.labelMedium, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(p['name'] as String, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
            Text((p['avg_score'] as num).toStringAsFixed(1), style: Theme.of(context).textTheme.titleLarge),
          ]),
        ),
      );

  Widget _predictionSection(BuildContext context, WidgetRef ref, MatchInfo m, Map<String, dynamic> j) {
    final t = Theme.of(context).textTheme;
    final mine = Prediction.maybe(j['my_prediction']);
    final canPredict = j['can_predict'] == true;
    final crowd = j['crowd'] == null ? null : Map<String, dynamic>.from(j['crowd'] as Map);
    final friends = (j['friends_predictions'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('🎯 Palpite', style: t.titleMedium),
            const SizedBox(height: 8),
            if (canPredict)
              Row(children: [
                Expanded(child: Text(mine == null ? 'Palpites abrem até o apito inicial.' : 'Você palpitou: ${mine.describe(m)}')),
                FilledButton(onPressed: () => showPredictionSheet(context, match: m, current: mine), child: Text(mine == null ? 'Palpitar' : 'Editar')),
              ])
            else if (mine != null)
              Text('Você palpitou: ${mine.describe(m)}${mine.points == null ? ' · aguardando o fim do jogo' : ' · ${mine.points == 0 ? 'errou' : mine.points == 5 ? 'na mosca! +5' : 'acertou o resultado +${mine.points}'}'}')
            else
              Text('Você não palpitou neste jogo.', style: t.bodySmall),
            if (crowd != null && (crowd['total'] as int) > 0) ...[
              const SizedBox(height: 12),
              Text('O que a torcida palpitou (${crowd['total']})', style: t.labelMedium),
              const SizedBox(height: 4),
              for (final e in [(m.home.shortName, 'home'), ('Empate', 'draw'), (m.away.shortName, 'away')])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    SizedBox(width: 56, child: Text(e.$1, style: t.bodySmall)),
                    Expanded(child: LinearProgressIndicator(value: (crowd[e.$2] as int) / (crowd['total'] as int), minHeight: 8)),
                    SizedBox(width: 44, child: Text('${((crowd[e.$2] as int) * 100 / (crowd['total'] as int)).round()}%', textAlign: TextAlign.end, style: t.bodySmall)),
                  ]),
                ),
            ],
            if (friends.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Palpites de quem você segue', style: t.labelMedium),
              for (final f in friends)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  onTap: () => context.push('/u/${f['username']}'),
                  leading: Avatar(UserLite.from(f), size: 32),
                  title: Text('@${f['username']}'),
                  subtitle: Text(Prediction.from(f).describe(m)),
                  trailing: f['points'] == null ? null : Text('+${f['points']}', style: t.titleSmall),
                ),
            ],
          ]),
        ),
      ),
    );
  }
}
