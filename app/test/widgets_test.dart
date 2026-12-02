import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pe_frio/core/models.dart';
import 'package:pe_frio/widgets/common.dart';
import 'package:pe_frio/widgets/share_card.dart';

void main() {
  testWidgets('Stars: toque na metade esquerda dá meia estrela, na direita estrela inteira, repetir zera', (tester) async {
    double v = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: StatefulBuilder(builder: (c, set) => Center(child: Stars(v, size: 40, onChanged: (n) => set(() => v = n))))),
    ));
    final first = tester.getTopLeft(find.byType(Icon).first);
    await tester.tapAt(first + const Offset(5, 20)); // esquerda da 1ª estrela
    expect(v, 0.5);
    await tester.tapAt(first + const Offset(35, 20)); // direita da 1ª estrela
    expect(v, 1.0);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(first + const Offset(35, 20)); // mesma de novo => limpa
    expect(v, 0);
    final third = tester.getTopLeft(find.byType(Icon).at(2));
    await tester.tapAt(third + const Offset(35, 20));
    expect(v, 3.0);
  });

  test('MatchInfo / LogItem parseiam o JSON da API', () {
    final json = {
      'id': 'l1', 'rating': 4.5, 'review': 'bom', 'watched_where': 'bar', 'watched_how': 'full', 'is_late': false,
      'likes_count': 2, 'comments_count': 1, 'liked_by_me': true, 'created_at': '2026-12-01T20:00:00Z',
      'author': {'id': 'u1', 'username': 'ana', 'display_name': null, 'avatar_url': null},
      'match': {
        'id': 7, 'kickoff_at': '2026-12-01T19:00:00Z', 'status': 'finished', 'matchday': 3, 'home_score': 2, 'away_score': 1,
        'competition': 'Série A', 'season': 2026,
        'home': {'id': 1, 'name': 'Corinthians', 'short_name': 'COR', 'crest_url': null},
        'away': {'id': 2, 'name': 'Palmeiras', 'short_name': 'PAL', 'crest_url': null},
      },
    };
    final l = LogItem.from(json);
    expect(l.match.score, '2 x 1');
    expect(l.author.name, '@ana');
    expect(l.rating, 4.5);
    expect(l.likedByMe, isTrue);
    expect(l.match.started, isTrue);
  });

  testWidgets('ShareCard do índice renderiza o número e o veredito', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SizedBox(width: 360, child: ShareCard.index(team: 'COR', indice: -23, aprovViu: 31, aprovNaoViu: 54, username: 'ana'))),
    ));
    expect(find.text('−23'), findsOneWidget);
    expect(find.textContaining('Pé-frio confirmado'), findsOneWidget);
    expect(find.textContaining('vence 31%'), findsOneWidget);
    expect(find.text('@ana'), findsOneWidget);
  });

  testWidgets('ShareCard sem amostra mostra traço', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SizedBox(width: 360, child: ShareCard.index(team: 'COR', indice: null, aprovViu: null, aprovNaoViu: null, username: 'ana'))),
    ));
    expect(find.text('—'), findsOneWidget);
    expect(find.text('Amostra pequena'), findsOneWidget);
  });
}
