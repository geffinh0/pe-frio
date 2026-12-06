import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api.dart';
import '../core/auth.dart';
import '../core/models.dart';
import '../core/pe_frio.dart';
import '../widgets/common.dart';
import '../widgets/paged_logs.dart';
import '../widgets/share_card.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.username});
  final String? username; // null = o meu perfil (aba)
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  String _tab = 'diary';

  @override
  Widget build(BuildContext context) {
    final meUser = ref.watch(authProvider).value;
    final username = widget.username ?? meUser?['username'] as String?;
    if (username == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final isTab = widget.username == null;
    return Scaffold(
      appBar: AppBar(
        title: Text('@$username'),
        actions: [if (isTab || username == meUser?['username']) IconButton(icon: const Icon(Icons.settings_outlined), onPressed: () => context.push('/settings'))],
      ),
      body: PagedLogs(
        path: '/users/$username/logs',
        query: {'tab': _tab},
        emptyText: _tab == 'diary' ? 'Nenhum jogo no diário ainda.' : 'Nenhuma resenha ainda.',
        header: _Header(username: username, tab: _tab, onTab: (t) => setState(() => _tab = t)),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.username, required this.tab, required this.onTab});
  final String username, tab;
  final ValueChanged<String> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(feedVersionProvider);
    final prof = ref.watch(getProvider('/users/$username'));
    return AsyncView<dynamic>(prof, onRetry: () => ref.invalidate(getProvider('/users/$username')), builder: (data) {
      final p = Map<String, dynamic>.from(data as Map);
      final u = UserLite.from(p);
      final t = Theme.of(context).textTheme;
      final isMe = p['is_me'] == true;
      final followed = p['followed_by_me'] == true;
      Widget stat(String n, String label, [VoidCallback? onTap]) => InkWell(
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(8), child: Column(children: [Text(n, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)), Text(label, style: t.bodySmall)])),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(children: [
            Avatar(u, size: 72),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(u.name, style: t.titleLarge),
              if (p['bio'] != null && (p['bio'] as String).isNotEmpty) Text(p['bio'] as String, style: t.bodyMedium),
            ])),
          ]),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          stat('${p['logs_count']}', 'jogos'),
          stat('${p['followers_count']}', 'seguidores', () => context.push('/u/$username/followers')),
          stat('${p['following_count']}', 'seguindo', () => context.push('/u/$username/following')),
        ]),
        if (!isMe)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: followed
                  ? OutlinedButton(onPressed: () => _toggle(context, ref, true), child: const Text('Seguindo'))
                  : FilledButton(onPressed: () => _toggle(context, ref, false), child: const Text('Seguir')),
            ),
          ),
        _PeFrioCard(pe: p['pe_frio'] == null ? null : Map<String, dynamic>.from(p['pe_frio'] as Map), username: username, isMe: isMe),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'diary', label: Text('Diário')), ButtonSegment(value: 'reviews', label: Text('Resenhas'))],
            selected: {tab},
            onSelectionChanged: (s) => onTab(s.first),
          ),
        ),
      ]);
    });
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool followed) async {
    try {
      final api = ref.read(apiProvider);
      followed ? await api.delete('/users/$username/follow') : await api.put('/users/$username/follow');
      ref.invalidate(getProvider('/users/$username'));
      ref.read(feedVersionProvider.notifier).state++;
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class _PeFrioCard extends StatelessWidget {
  const _PeFrioCard({required this.pe, required this.username, required this.isMe});
  final Map<String, dynamic>? pe;
  final String username;
  final bool isMe;

  static Color _color(BuildContext context, int? idx) =>
      idx == null ? Theme.of(context).colorScheme.outline : (idx <= -5 ? Colors.lightBlue : (idx >= 5 ? Colors.deepOrange : Colors.grey));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (pe == null) {
      return const Card(margin: EdgeInsets.all(12), child: Padding(padding: EdgeInsets.all(16), child: Text('Sem clube do coração: o Índice Pé-Frio precisa de um time.')));
    }
    final total = Map<String, dynamic>.from(pe!['total'] as Map);
    final presenca = Map<String, dynamic>.from(pe!['presenca'] as Map);
    final palpite = pe!['palpite'] == null ? null : Map<String, dynamic>.from(pe!['palpite'] as Map);
    final bolao = pe!['bolao'] == null ? null : Map<String, dynamic>.from(pe!['bolao'] as Map);
    final idx = total['indice'] as int?;
    final v = idx == null ? null : verdictFor(idx);
    final idxPresenca = presenca['indice'] as int?;
    final idxPalpite = palpite?['indice'] as int?;
    final viu = (presenca['aprov_viu'] as num?)?.toInt();
    final nao = (presenca['aprov_nao_viu'] as num?)?.toInt();
    final vitPalp = (palpite?['vitorias_palpitadas'] as num?)?.toInt() ?? 0;

    Widget part(String label, int? value, String detail) => Expanded(
          child: Column(children: [
            Text(label, style: t.labelMedium),
            Text(value == null ? '—' : signed(value), style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: _color(context, value))),
            Text(detail, style: t.labelSmall, textAlign: TextAlign.center),
          ]),
        );

    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Text('ÍNDICE PÉ-FRIO · ${pe!['team']} · ${pe!['season']}', style: t.labelMedium),
          Text(idx == null ? '—' : signed(idx), style: t.displayMedium?.copyWith(fontWeight: FontWeight.w900, color: _color(context, idx))),
          Text(v == null ? (total['hint'] as String? ?? '') : '${v.emoji} ${v.label}', style: t.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            part('👀 Assistindo', idxPresenca, viu == null || nao == null ? (presenca['hint'] as String? ?? 'poucos jogos') : 'vendo $viu% · sem ver $nao%'),
            part('🎯 Palpitando', idxPalpite, palpite == null || idxPalpite == null ? (palpite?['hint'] as String? ?? 'palpite nos jogos do seu time') : 'palpitou vitória $vitPalp×'),
          ]),
          if (bolao != null && (bolao['palpites'] as int? ?? 0) > 0) ...[
            const SizedBox(height: 12),
            Text('Bolão: ${bolao['pontos']} pts · ${bolao['exatos']} na mosca · ${bolao['acertos']} resultados certos em ${bolao['palpites']} palpites', style: t.bodySmall, textAlign: TextAlign.center),
          ],
          const SizedBox(height: 8),
          Text('É brincadeira: com poucos jogos a diferença é quase sempre sorte.', style: t.labelSmall, textAlign: TextAlign.center),
          if (isMe && idx != null)
            TextButton.icon(
              icon: const Icon(Icons.ios_share, size: 18),
              label: const Text('Compartilhar meu índice'),
              onPressed: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: ShareCardPreview(
                    card: ShareCard.index(team: pe!['team'] as String, indice: idx, aprovViu: viu, aprovNaoViu: nao, indicePresenca: idxPresenca, indicePalpite: idxPalpite, username: username),
                    caption: idx < 0 ? 'Meu Índice Pé-Frio: ${signed(idx)}. Qual é o seu?' : 'Meu Índice Pé-Frio: ${signed(idx)}. Prove que você não é pé-frio!',
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
