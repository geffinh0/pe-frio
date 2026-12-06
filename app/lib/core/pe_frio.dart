/// Regras do Índice Pé-Frio (espelham a view `pe_frio` do banco; usadas no cartão e nos testes).
enum Verdict { confirmado, suspeito, neutro, quenteTeste, quenteOficial }

extension VerdictInfo on Verdict {
  String get label => switch (this) {
        Verdict.confirmado => 'Pé-frio confirmado',
        Verdict.suspeito => 'Suspeito de pé-frio',
        Verdict.neutro => 'Neutro',
        Verdict.quenteTeste => 'Pé-quente em teste',
        Verdict.quenteOficial => 'Pé-quente oficial',
      };
  String get emoji => switch (this) {
        Verdict.confirmado => '🥶',
        Verdict.suspeito => '🧊',
        Verdict.neutro => '😐',
        Verdict.quenteTeste => '🌡️',
        Verdict.quenteOficial => '🔥',
      };
}

Verdict verdictFor(int index) {
  if (index <= -15) return Verdict.confirmado;
  if (index <= -5) return Verdict.suspeito;
  if (index <= 4) return Verdict.neutro;
  if (index <= 14) return Verdict.quenteTeste;
  return Verdict.quenteOficial;
}

const minSample = 5;

/// Aproveitamento em % (vitória 3, empate 1, derrota 0), arredondado como na spec.
int? aproveitamento({required int wins, required int draws, required int games}) {
  if (games == 0) return null;
  return ((wins * 3 + draws) * 100 / (3 * games)).round();
}

/// Índice = aproveitamento vendo − aproveitamento sem ver. Nulo se faltar amostra (5 e 5 jogos).
int? peFrioIndex({required int? aprovViu, required int? aprovNaoViu, required int gamesViu, required int gamesNaoViu}) {
  if (aprovViu == null || aprovNaoViu == null) return null;
  if (gamesViu < minSample || gamesNaoViu < minSample) return null;
  return aprovViu - aprovNaoViu;
}

String signed(int v) => v > 0 ? '+$v' : (v < 0 ? '−${-v}' : '0');

/// Índice Pé-Frio TOTAL: média dos componentes que já têm amostra (presença e palpite).
/// Arredonda metades para longe do zero, igual ao `round` do Postgres usado na view `pe_frio_total`.
int? combineIndices(int? presenca, int? palpite) {
  final v = [presenca, palpite].whereType<int>().toList();
  if (v.isEmpty) return null;
  return (v.reduce((a, b) => a + b) / v.length).round();
}

/// Pontos do bolão: placar exato 5, resultado 3, errou 0 (espelha `score_predictions` no banco).
int scorePrediction({required String pick, int? homeGoals, int? awayGoals, required int homeScore, required int awayScore}) {
  if (homeGoals != null && awayGoals != null && homeGoals == homeScore && awayGoals == awayScore) return 5;
  final result = homeScore > awayScore ? 'home' : (homeScore < awayScore ? 'away' : 'draw');
  return pick == result ? 3 : 0;
}

/// Resultado a partir do placar cravado ('home' | 'draw' | 'away').
String pickFromGoals(int home, int away) => home > away ? 'home' : (home < away ? 'away' : 'draw');
