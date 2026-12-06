import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api.dart';
import '../core/models.dart';
import '../core/pe_frio.dart';
import 'common.dart';
import 'paged_logs.dart';

/// Painel de palpite: escolha o resultado e, se quiser, crave o placar (vale mais pontos).
/// Retorna true se salvou ou removeu.
Future<bool> showPredictionSheet(BuildContext context, {required MatchInfo match, Prediction? current}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => PredictionSheet(match: match, current: current),
  );
  return r ?? false;
}

class PredictionSheet extends ConsumerStatefulWidget {
  const PredictionSheet({super.key, required this.match, this.current});
  final MatchInfo match;
  final Prediction? current;
  @override
  ConsumerState<PredictionSheet> createState() => _PredictionSheetState();
}

class _PredictionSheetState extends ConsumerState<PredictionSheet> {
  String? _pick;
  int? _home, _away;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final c = widget.current;
    _pick = c?.pick;
    _home = c?.homeGoals;
    _away = c?.awayGoals;
  }

  bool get _hasScore => _home != null && _away != null;

  void _setScore(int? h, int? a) => setState(() {
        _home = h;
        _away = a;
        if (h != null && a != null) _pick = pickFromGoals(h, a); // o placar manda no resultado
      });

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
      ref.read(feedVersionProvider.notifier).state++;
      ref.invalidate(getProvider('/matches/${widget.match.id}'));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, e);
      }
    }
  }

  Future<void> _save() => _run(() async {
        await ref.read(apiProvider).put('/matches/${widget.match.id}/prediction', {
          if (_pick != null) 'pick': _pick,
          if (_hasScore) 'home_goals': _home,
          if (_hasScore) 'away_goals': _away,
        });
      });

  Future<void> _remove() => _run(() async => ref.read(apiProvider).delete('/matches/${widget.match.id}/prediction'));

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Seu palpite', style: t.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text('${m.home.shortName} x ${m.away.shortName} · ${shortDate(m.kickoff)}', style: t.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 'home', label: Text(m.home.shortName)),
              const ButtonSegment(value: 'draw', label: Text('Empate')),
              ButtonSegment(value: 'away', label: Text(m.away.shortName)),
            ],
            selected: {if (_pick != null) _pick!},
            onSelectionChanged: _busy
                ? null
                : (s) => setState(() {
                      _pick = s.isEmpty ? null : s.first;
                      // trocar o resultado invalida um placar que não combina com ele
                      if (_hasScore && _pick != null && pickFromGoals(_home!, _away!) != _pick) {
                        _home = null;
                        _away = null;
                      }
                    }),
          ),
          const SizedBox(height: 20),
          Text('Quer cravar o placar? (opcional)', style: t.titleSmall, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Stepper(label: m.home.shortName, value: _home, onChanged: _busy ? null : (v) => _setScore(v, _away ?? 0)),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('x', style: TextStyle(fontSize: 20))),
            _Stepper(label: m.away.shortName, value: _away, onChanged: _busy ? null : (v) => _setScore(_home ?? 0, v)),
          ]),
          const SizedBox(height: 8),
          Text('Placar exato: 5 pontos · só o resultado: 3 pontos.', style: t.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy || _pick == null ? null : _save, child: Text(widget.current == null ? 'Palpitar' : 'Salvar palpite')),
          if (widget.current != null) TextButton(onPressed: _busy ? null : _remove, child: const Text('Remover palpite')),
        ]),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.label, required this.value, required this.onChanged});
  final String label;
  final int? value;
  final ValueChanged<int>? onChanged;
  @override
  Widget build(BuildContext context) {
    final v = value ?? 0;
    return Column(children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      Row(children: [
        IconButton(
          tooltip: 'Menos um gol de $label',
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: onChanged == null || value == null || v <= 0 ? null : () => onChanged!(v - 1),
        ),
        SizedBox(width: 28, child: Text(value == null ? '–' : '$v', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall)),
        IconButton(
          tooltip: 'Mais um gol de $label',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: onChanged == null || v >= 20 ? null : () => onChanged!(v + 1),
        ),
      ]),
    ]);
  }
}
