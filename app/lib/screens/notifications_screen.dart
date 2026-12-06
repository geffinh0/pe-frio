import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api.dart';
import '../core/models.dart';
import '../widgets/common.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  late Future<Json> _future = _load();

  Future<Json> _load() async {
    final api = ref.read(apiProvider);
    final res = Map<String, dynamic>.from(await api.get('/notifications', query: {'limit': 50}) as Map);
    api.post('/notifications/read', {}).catchError((_) {}); // abrir a tela marca como lido
    return res;
  }

  String _text(Map n) {
    final actor = n['actor'] == null ? 'Alguém' : '@${(n['actor'] as Map)['username']}';
    final m = n['match'] as Map?;
    final game = m == null ? '' : ' (${m['home']} ${m['home_score'] ?? ''} x ${m['away_score'] ?? ''} ${m['away']})';
    return switch (n['type']) {
      'follow' => '$actor começou a seguir você',
      'like' => '$actor curtiu sua resenha$game',
      'comment' => '$actor comentou no seu registro$game',
      'mention' => '$actor mencionou você$game',
      'prediction' => switch (n['points']) {
          5 => 'Na mosca! 🎯 Você cravou o placar e ganhou 5 pontos$game',
          3 => 'Acertou o resultado ✅ +3 pontos$game',
          _ => 'Palpite errado 😬$game',
        },
      'final_whistle' => 'Fim de jogo!$game Você viu? Registre agora',
      _ => 'Novidade',
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Notificações')),
        body: FutureBuilder<Json>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return AsyncView<void>(AsyncError(snap.error!, StackTrace.empty), builder: (_) => const SizedBox(), onRetry: () => setState(() => _future = _load()));
            final items = (snap.data!['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
            if (items.isEmpty) return const EmptyState('Nada por aqui ainda.', icon: Icons.notifications_none);
            return ListView(children: [
              for (final n in items)
                ListTile(
                  leading: n['actor'] == null ? const CircleAvatar(child: Icon(Icons.sports)) : Avatar(UserLite.from(Map<String, dynamic>.from(n['actor'] as Map))),
                  title: Text(_text(n)),
                  subtitle: Text(relative(DateTime.parse(n['created_at'] as String).toLocal())),
                  tileColor: n['read_at'] == null ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .25) : null,
                  onTap: () {
                    if (n['watch_log_id'] != null) {
                      context.push('/log/${n['watch_log_id']}');
                    } else if (n['match_id'] != null) {
                      context.push('/match/${n['match_id']}');
                    } else if (n['actor'] != null) {
                      context.push('/u/${(n['actor'] as Map)['username']}');
                    }
                  },
                ),
            ]);
          },
        ),
      );
}
