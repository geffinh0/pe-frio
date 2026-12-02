import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api.dart';
import '../core/auth.dart';
import '../core/models.dart';
import '../widgets/common.dart';
import '../widgets/log_card.dart';
import '../widgets/paged_logs.dart';

class LogScreen extends ConsumerStatefulWidget {
  const LogScreen(this.id, {super.key});
  final String id;
  @override
  ConsumerState<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends ConsumerState<LogScreen> {
  final _text = TextEditingController();
  String? _replyTo, _replyName;
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(apiProvider).post('/logs/${widget.id}/comments', {'body': body, if (_replyTo != null) 'parent_id': _replyTo});
      _text.clear();
      setState(() { _replyTo = null; _replyName = null; });
      ref.invalidate(getProvider('/logs/${widget.id}/comments'));
      ref.invalidate(getProvider('/logs/${widget.id}'));
      ref.read(feedVersionProvider.notifier).state++;
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _delete(String commentId) async {
    try {
      await ref.read(apiProvider).delete('/comments/$commentId');
      ref.invalidate(getProvider('/logs/${widget.id}/comments'));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final log = ref.watch(getProvider('/logs/${widget.id}'));
    final comments = ref.watch(getProvider('/logs/${widget.id}/comments'));
    final me = ref.watch(authProvider).value?['id'];
    return Scaffold(
      appBar: AppBar(title: const Text('Resenha')),
      body: Column(children: [
        Expanded(
          child: AsyncView<dynamic>(log, onRetry: () => ref.invalidate(getProvider('/logs/${widget.id}')), builder: (data) {
            final l = LogItem.from(Map<String, dynamic>.from(data as Map));
            return ListView(children: [
              LogCard(l, full: true, onDeleted: () => context.pop()),
              AsyncView<dynamic>(comments, builder: (cs) {
                final top = (cs as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
                if (top.isEmpty) return const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Seja o primeiro a comentar.')));
                return Column(children: [
                  for (final c in top) ...[
                    _comment(c, me, l, false),
                    for (final r in (c['replies'] as List)) _comment(Map<String, dynamic>.from(r as Map), me, l, true),
                  ],
                ]);
              }),
            ]);
          }),
        ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 8 + MediaQuery.of(context).viewInsets.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_replyName != null)
                Row(children: [
                  Expanded(child: Text('Respondendo @$_replyName', style: Theme.of(context).textTheme.bodySmall)),
                  IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() { _replyTo = null; _replyName = null; })),
                ]),
              Row(children: [
                Expanded(child: TextField(controller: _text, maxLength: 300, decoration: const InputDecoration(hintText: 'Comente (use @ para marcar)', counterText: '', isDense: true))),
                IconButton(onPressed: _sending ? null : _send, icon: const Icon(Icons.send)),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _comment(Map<String, dynamic> c, Object? me, LogItem log, bool reply) {
    final a = UserLite.from(Map<String, dynamic>.from(c['author'] as Map));
    final canDelete = me == a.id || me == log.author.id;
    return Padding(
      padding: EdgeInsets.fromLTRB(reply ? 56 : 16, 6, 8, 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(onTap: () => context.push('/u/${a.username}'), child: Avatar(a, size: 30)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a.name} · ${relative(DateTime.parse(c['created_at'] as String).toLocal())}', style: Theme.of(context).textTheme.labelMedium),
            Text(c['body'] as String),
            if (!reply)
              GestureDetector(
                onTap: () => setState(() { _replyTo = c['id'] as String; _replyName = a.username; }),
                child: Padding(padding: const EdgeInsets.only(top: 2), child: Text('Responder', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.primary))),
              ),
          ]),
        ),
        if (canDelete) IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.delete_outline, size: 18), onPressed: () => _delete(c['id'] as String)),
      ]),
    );
  }
}
