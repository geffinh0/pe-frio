import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pe_frio/core/auth.dart';
import 'package:pe_frio/core/models.dart';
import 'package:pe_frio/core/pe_frio.dart';
import 'package:pe_frio/widgets/prediction_sheet.dart';
import 'package:pe_frio/widgets/recovery_code_overlay.dart';

MatchInfo _match() => MatchInfo(
      id: 1,
      kickoff: DateTime.now().add(const Duration(days: 1)),
      status: 'scheduled',
      home: Team(1, 'Corinthians', 'COR'),
      away: Team(2, 'Palmeiras', 'PAL'),
    );

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('índice total: média dos componentes, metade arredonda para longe do zero (−50 e +39 => −6)', () {
    expect(combineIndices(39, -50), -6);
    expect(combineIndices(null, -20), -20);
    expect(combineIndices(10, null), 10);
    expect(combineIndices(null, null), isNull);
    expect(combineIndices(5, 6), 6);
  });

  test('pontos do bolão: 5 placar exato, 3 resultado, 0 erro', () {
    expect(scorePrediction(pick: 'home', homeGoals: 2, awayGoals: 1, homeScore: 2, awayScore: 1), 5);
    expect(scorePrediction(pick: 'home', homeGoals: 3, awayGoals: 0, homeScore: 2, awayScore: 1), 3);
    expect(scorePrediction(pick: 'draw', homeScore: 1, awayScore: 1), 3);
    expect(scorePrediction(pick: 'away', homeScore: 1, awayScore: 1), 0);
  });

  test('pickFromGoals e Prediction.describe', () {
    expect(pickFromGoals(2, 1), 'home');
    expect(pickFromGoals(0, 0), 'draw');
    expect(pickFromGoals(0, 3), 'away');
    final m = _match();
    expect(Prediction(pick: 'home', homeGoals: 2, awayGoals: 1).describe(m), 'COR 2 x 1 PAL');
    expect(Prediction(pick: 'away').describe(m), 'vitória do PAL');
    expect(Prediction(pick: 'draw').describe(m), 'empate');
    expect(m.canPredict, isTrue);
  });

  testWidgets('painel de palpite: só habilita salvar com resultado; placar define o resultado', (tester) async {
    await tester.pumpWidget(ProviderScope(child: MaterialApp(home: Scaffold(body: PredictionSheet(match: _match())))));
    FilledButton button() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Palpitar'));
    expect(button().onPressed, isNull);

    await tester.tap(find.text('Empate'));
    await tester.pump();
    expect(button().onPressed, isNotNull);

    // somar um gol ao mandante cria o placar 1 x 0 e troca o resultado para vitória do COR
    await tester.tap(find.byTooltip('Mais um gol de COR'));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    final seg = tester.widget<SegmentedButton<String>>(find.byType(SegmentedButton<String>));
    expect(seg.selected, {'home'});
  });

  testWidgets('overlay do código de recuperação só libera depois de marcar "anotei"', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(pendingRecoveryCodeProvider.notifier).state = 'ABCD-EFGH-JKMN-PQRS';
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: RecoveryCodeOverlay(code: 'ABCD-EFGH-JKMN-PQRS'))),
    ));
    expect(find.text('ABCD-EFGH-JKMN-PQRS'), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(container.read(pendingRecoveryCodeProvider), isNotNull); // ainda travado

    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(container.read(pendingRecoveryCodeProvider), isNull);
  });
}
