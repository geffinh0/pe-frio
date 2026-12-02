import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/auth.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import '../widgets/paged_logs.dart';
import '../widgets/share_card.dart';

/// Folha "Registrar": [escolher jogo] → onde/quanto viu/estrelas/resenha → nota dos jogadores → card.
Future<void> showRegisterSheet(BuildContext context, {MatchInfo? match}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .92,
        maxChildSize: .95,
        builder: (_, scroll) => RegisterSheet(initialMatch: match, scroll: scroll),
      ),
    );

enum _Step { pick, details, players, done }

class RegisterSheet extends ConsumerStatefulWidget {
  const RegisterSheet({super.key, this.initialMatch, required this.scroll});
  final MatchInfo? initialMatch;
  final ScrollController scroll;
  @override
  ConsumerState<RegisterSheet> createState() => _RegisterSheetState();
}

class _RegisterSheetState extends ConsumerState<RegisterSheet> {
  _Step _step = _Step.pick;
  MatchInfo? _match;
  String _where = 'tv', _how = 'full';
  double _rating = 0;
  final _review = TextEditingController();
  String? _logId;
  List<Json> _players = [];
  final _scores = <int, double>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialMatch != null) _select(widget.initialMatch!);
  }

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  Future<void> _select(MatchInfo m) async {
    setState(() => _busy = true);
    try {
      final page = Map<String, dynamic>.from(await ref.read(apiProvider).get('/matches/${m.id}') as Map);
      final my = page['my_log'] as Map?;
      setState(() {
        _match = m;
        if (my != null) {
          _logId = my['id'] as String;
          _where = my['watched_where'] as String;
          _how = my['watched_how'] as String;
          _rating = (my['rating'] as num?)?.toDouble() ?? 0;
          _review.text = (my['review'] as String?) ?? '';
        }
        for (final r in (page['my_player_ratings'] as List)) {
          _scores[r['player_id'] as int] = (r['score'] as num).toDouble();
        }
        _players = (page['boletim'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _step = _Step.details;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      final body = {
        'watched_where': _where,
        'watched_how': _how,
        'rating': _rating == 0 ? null : _rating,
        'review': _review.text.trim().isEmpty ? null : _review.text.trim(),
      };
      if (_logId == null) {
        final res = await api.post('/logs', {...body, 'match_id': _match!.id}) as Map;
        _logId = res['id'] as String;
      } else {
        await api.patch('/logs/$_logId', body);
      }
      ref.read(feedVersionProvider.notifier).state++;
      final rateable = _players.where((p) => p['role'] != 'reserva' || p['votes'] != null).isNotEmpty;
      setState(() => _step = rateable && _players.isNotEmpty ? _Step.players : _Step.done);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePlayers() async {
    setState(() => _busy = true);
    try {
      if (_scores.isNotEmpty) {
        await ref.read(apiProvider).put('/matches/${_match!.id}/ratings', {
          'ratings': [for (final e in _scores.entries) {'player_id': e.key, 'score': e.value}],
        });
      }
      setState(() => _step = _Step.done);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      _Step.pick => _pick(),
      _Step.details => _details(),
      _Step.players => _playersStep(),
      _Step.done => _done(),
    };
    return ListView(controller: widget.scroll, padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom), children: [
      if (_busy) const LinearProgressIndicator(),
      body,
    ]);
  }

  // 1) escolher o jogo
  Widget _pick() {
    final fav = ref.watch(authProvider).value?['favorite_team_id'];
    // data truncada no dia: a URL precisa ser estável entre rebuilds, senão o provider refaz a requisição sem parar
    final d = DateTime.now().toUtc().subtract(const Duration(days: 14));
    final from = DateTime.utc(d.year, d.month, d.day).toIso8601String();
    final list = ref.watch(getProvider('/matches?from=${Uri.encodeQueryComponent(from)}&limit=80'));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Qual jogo você viu?', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      AsyncView<dynamic>(list, builder: (data) {
        final ms = (data as List).map((e) => MatchInfo.from(Map<String, dynamic>.from((e as Map)['match'] as Map))).where((m) => m.started).toList()
          ..sort((a, b) {
            final fa = (a.home.id == fav || a.away.id == fav) ? 0 : 1;
            final fb = (b.home.id == fav || b.away.id == fav) ? 0 : 1;
            return fa != fb ? fa - fb : b.kickoff.compareTo(a.kickoff);
          });
        if (ms.isEmpty) return const EmptyState('Nenhum jogo recente para registrar.');
        return Column(children: [
          for (final m in ms)
            ListTile(
              leading: TeamBadge(m.home, size: 32),
              trailing: TeamBadge(m.away, size: 32),
              title: Text('${m.home.shortName}  ${m.score}  ${m.away.shortName}', textAlign: TextAlign.center),
              subtitle: Text('${m.competition} · ${shortDate(m.kickoff)}', textAlign: TextAlign.center),
              onTap: () => _select(m),
            ),
        ]);
      }),
    ]);
  }

  // 2) detalhes do registro
  Widget _details() {
    final m = _match!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      MatchScoreRow(m),
      const SizedBox(height: 16),
      Text('Onde você assistiu?', style: Theme.of(context).textTheme.titleSmall),
      Wrap(spacing: 8, children: [for (final e in whereLabels.entries) ChoiceChip(label: Text(e.value), selected: _where == e.key, onSelected: (_) => setState(() => _where = e.key))]),
      const SizedBox(height: 12),
      Text('Quanto você viu?', style: Theme.of(context).textTheme.titleSmall),
      Wrap(spacing: 8, children: [for (final e in howLabels.entries) ChoiceChip(label: Text(e.value), selected: _how == e.key, onSelected: (_) => setState(() => _how = e.key))]),
      if (_how == 'highlights')
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('“Só os gols” não conta como assistido no seu Índice Pé-Frio.', style: Theme.of(context).textTheme.bodySmall)),
      const SizedBox(height: 16),
      Center(child: Stars(_rating, size: 44, onChanged: (v) => setState(() => _rating = v))),
      const SizedBox(height: 12),
      TextField(controller: _review, maxLength: 500, maxLines: 4, decoration: const InputDecoration(labelText: 'Resenha (opcional)', border: OutlineInputBorder())),
      const SizedBox(height: 8),
      FilledButton(onPressed: _busy ? null : _save, child: Text(_logId == null ? 'Registrar jogo' : 'Salvar alterações')),
    ]);
  }

  // 3) nota dos jogadores (pode pular)
  Widget _playersStep() {
    final groups = <int, List<Json>>{};
    for (final p in _players) {
      groups.putIfAbsent(p['team_id'] as int, () => []).add(p);
    }
    final teamName = {_match!.home.id: _match!.home.name, _match!.away.id: _match!.away.name};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Nota dos jogadores', style: Theme.of(context).textTheme.titleLarge),
      Text('De 0 a 10. Dá para pular quem você não quer avaliar.', style: Theme.of(context).textTheme.bodySmall),
      for (final e in groups.entries) ...[
        Padding(padding: const EdgeInsets.only(top: 16, bottom: 4), child: Text(teamName[e.key] ?? '', style: Theme.of(context).textTheme.titleMedium)),
        for (final p in e.value)
          Row(children: [
            Expanded(flex: 3, child: Text('${p['name']}${p['role'] == 'tecnico' ? ' (técnico)' : ''}', overflow: TextOverflow.ellipsis)),
            Expanded(
              flex: 4,
              child: Slider(
                value: _scores[p['player_id'] as int] ?? 0,
                max: 10,
                divisions: 20,
                label: '${_scores[p['player_id'] as int] ?? 0}',
                onChanged: (v) => setState(() => _scores[p['player_id'] as int] = v),
              ),
            ),
            SizedBox(width: 32, child: Text(_scores.containsKey(p['player_id']) ? _scores[p['player_id']]!.toStringAsFixed(1) : '—', textAlign: TextAlign.end)),
          ]),
      ],
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: _busy ? null : () => setState(() => _step = _Step.done), child: const Text('Pular'))),
        const SizedBox(width: 12),
        Expanded(child: FilledButton(onPressed: _busy ? null : _savePlayers, child: const Text('Salvar notas'))),
      ]),
    ]);
  }

  // 4) pronto + card
  Widget _done() {
    final m = _match!;
    final me = ref.watch(authProvider).value;
    return Column(children: [
      Text('Registrado! ✅', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      ShareCardPreview(
        card: ShareCard.rating(match: '${m.home.shortName} ${m.score} ${m.away.shortName}', rating: _rating == 0 ? null : _rating, review: _review.text.trim(), username: me?['username'] as String? ?? ''),
        caption: 'Eu vi ${m.home.name} ${m.score} ${m.away.name} no Pé-Frio ⚽',
      ),
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fechar')),
    ]);
  }
}
