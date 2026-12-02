import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api.dart';
import '../core/auth.dart';
import '../core/models.dart';
import 'common.dart';

class LogCard extends ConsumerStatefulWidget {
  const LogCard(this.log, {super.key, this.onDeleted, this.full = false});
  final LogItem log;
  final VoidCallback? onDeleted;
  final bool full;
  @override
  ConsumerState<LogCard> createState() => _LogCardState();
}

class _LogCardState extends ConsumerState<LogCard> {
  LogItem get l => widget.log;

  Future<void> _toggleLike() async {
    final api = ref.read(apiProvider);
    final was = l.likedByMe;
    setState(() {
      l.likedByMe = !was;
      l.likes += was ? -1 : 1;
    });
    try {
      was ? await api.delete('/logs/${l.id}/like') : await api.put('/logs/${l.id}/like');
    } catch (e) {
      if (mounted) {
        setState(() {
          l.likedByMe = was;
          l.likes += was ? 1 : -1;
        });
        showError(context, e);
      }
    }
  }

  Future<void> _menu(bool mine) async {
    final api = ref.read(apiProvider);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (mine)
            ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Apagar registro'), onTap: () => Navigator.pop(context, 'delete'))
          else ...[
            ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Denunciar'), onTap: () => Navigator.pop(context, 'report')),
            ListTile(leading: const Icon(Icons.volume_off_outlined), title: Text('Silenciar @${l.author.username}'), onTap: () => Navigator.pop(context, 'mute')),
            ListTile(leading: const Icon(Icons.block), title: Text('Bloquear @${l.author.username}'), onTap: () => Navigator.pop(context, 'block')),
          ],
        ]),
      ),
    );
    if (action == null || !mounted) return;
    try {
      switch (action) {
        case 'delete':
          await api.delete('/logs/${l.id}');
          widget.onDeleted?.call();
        case 'report':
          await api.post('/reports', {'target_type': 'watch_log', 'target_id': l.id, 'reason': 'Conteúdo inadequado'});
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Denúncia enviada. Obrigado!')));
        case 'mute':
          await api.put('/blocks/${l.author.username}', {'muted': true});
          widget.onDeleted?.call();
        case 'block':
          await api.put('/blocks/${l.author.username}', {'muted': false});
          widget.onDeleted?.call();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authProvider).value?['id'];
    final mine = me == l.author.id;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.full ? null : () => context.push('/log/${l.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GestureDetector(onTap: () => context.push('/u/${l.author.username}'), child: Avatar(l.author, size: 36)),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: () => context.push('/u/${l.author.username}'),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.author.name, style: t.titleSmall),
                    Text('@${l.author.username} · ${relative(l.createdAt)}${l.isLate ? ' · registro tardio' : ''}', style: t.bodySmall?.copyWith(color: cs.outline)),
                  ]),
                ),
              ),
              IconButton(icon: const Icon(Icons.more_horiz), onPressed: () => _menu(mine)),
            ]),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => context.push('/match/${l.match.id}'),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: .5), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  TeamBadge(l.match.home, size: 28),
                  Expanded(child: Text('${l.match.home.shortName}  ${l.match.score}  ${l.match.away.shortName}', textAlign: TextAlign.center, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                  TeamBadge(l.match.away, size: 28),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              if (l.rating != null) ...[Stars(l.rating, size: 18), const SizedBox(width: 8)],
              Flexible(child: Text('${whereLabels[l.watchedWhere]} · ${howLabels[l.watchedHow]}', style: t.bodySmall?.copyWith(color: cs.outline))),
            ]),
            if (l.review != null && l.review!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(l.review!, style: t.bodyMedium, maxLines: widget.full ? null : 6, overflow: widget.full ? null : TextOverflow.ellipsis),
            ],
            const SizedBox(height: 4),
            Row(children: [
              TextButton.icon(
                onPressed: _toggleLike,
                icon: Icon(l.likedByMe ? Icons.favorite : Icons.favorite_border, size: 18, color: l.likedByMe ? Colors.redAccent : null),
                label: Text('${l.likes}'),
              ),
              TextButton.icon(
                onPressed: widget.full ? null : () => context.push('/log/${l.id}'),
                icon: const Icon(Icons.mode_comment_outlined, size: 18),
                label: Text('${l.comments}'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
