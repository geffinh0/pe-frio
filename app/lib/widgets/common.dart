import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../core/api.dart';
import '../core/models.dart';

void showError(BuildContext context, Object e) {
  final msg = e is ApiException ? e.message : 'Algo deu errado.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

String shortDate(DateTime d) => DateFormat("dd/MM 'às' HH:mm", 'pt_BR').format(d);
String relative(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'agora';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min';
  if (diff.inHours < 24) return '${diff.inHours} h';
  if (diff.inDays < 7) return '${diff.inDays} d';
  return DateFormat('dd/MM', 'pt_BR').format(d);
}

class Avatar extends StatelessWidget {
  const Avatar(this.user, {super.key, this.size = 40});
  final UserLite user;
  final double size;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: cs.primaryContainer,
      backgroundImage: user.avatarUrl == null ? null : CachedNetworkImageProvider(user.avatarUrl!),
      child: user.avatarUrl == null
          ? Text(user.username.substring(0, 1).toUpperCase(), style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.bold))
          : null,
    );
  }
}

/// Sem escudo oficial no MVP (marca registrada): cor derivada da sigla + a própria sigla.
class TeamBadge extends StatelessWidget {
  const TeamBadge(this.team, {super.key, this.size = 36});
  final Team team;
  final double size;
  @override
  Widget build(BuildContext context) {
    final h = team.shortName.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) % 360);
    final color = HSLColor.fromAHSL(1, h.toDouble(), .55, .38).toColor();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(team.shortName.length > 3 ? team.shortName.substring(0, 3) : team.shortName,
          style: TextStyle(color: Colors.white, fontSize: size * .32, fontWeight: FontWeight.w800)),
    );
  }
}

/// Estrelas de 0,5 a 5. `onChanged` nulo = só leitura.
class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.onChanged, this.size = 20});
  final double? value;
  final ValueChanged<double>? onChanged;
  final double size;
  @override
  Widget build(BuildContext context) {
    final v = value ?? 0;
    final color = Theme.of(context).colorScheme.tertiary;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 1; i <= 5; i++)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: onChanged == null
              ? null
              : (d) {
                  final half = d.localPosition.dx < size / 2;
                  final nv = half ? i - .5 : i.toDouble();
                  onChanged!(nv == v ? 0 : nv);
                },
          child: Icon(v >= i ? Icons.star_rounded : (v >= i - .5 ? Icons.star_half_rounded : Icons.star_outline_rounded), size: size, color: color),
        ),
    ]);
  }
}

class MatchScoreRow extends StatelessWidget {
  const MatchScoreRow(this.match, {super.key, this.big = false});
  final MatchInfo match;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = big ? t.headlineMedium : t.titleMedium;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Expanded(child: Column(children: [TeamBadge(match.home, size: big ? 56 : 36), const SizedBox(height: 4), Text(match.home.name, textAlign: TextAlign.center, style: t.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis)])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(match.started ? match.score : 'x', style: style?.copyWith(fontWeight: FontWeight.w800))),
      Expanded(child: Column(children: [TeamBadge(match.away, size: big ? 56 : 36), const SizedBox(height: 4), Text(match.away.name, textAlign: TextAlign.center, style: t.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis)])),
    ]);
  }
}

/// Carrega um Future do Riverpod e mostra carregando / erro com "tentar de novo".
class AsyncView<T> extends StatelessWidget {
  const AsyncView(this.value, {super.key, required this.builder, this.onRetry});
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => value.when(
        data: builder,
        loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(e is ApiException ? e.message : 'Algo deu errado.', textAlign: TextAlign.center),
              if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Tentar de novo')),
            ]),
          ),
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.sports_soccer});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          ]),
        ),
      );
}

/// Atalho: `ref.watch(jsonProvider('/path'))`.
final getProvider = FutureProvider.autoDispose.family<dynamic, String>((ref, path) => ref.read(apiProvider).get(path));
