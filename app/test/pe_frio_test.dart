import 'package:flutter_test/flutter_test.dart';
import 'package:pe_frio/core/pe_frio.dart';

void main() {
  test('exemplo da spec: viu 5V 4E 7D (40%), não viu 11V 6E 5D (59%) => -19', () {
    final viu = aproveitamento(wins: 5, draws: 4, games: 16);
    final naoViu = aproveitamento(wins: 11, draws: 6, games: 22);
    expect(viu, 40);
    expect(naoViu, 59);
    final idx = peFrioIndex(aprovViu: viu, aprovNaoViu: naoViu, gamesViu: 16, gamesNaoViu: 22);
    expect(idx, -19);
    expect(verdictFor(idx!), Verdict.confirmado);
  });

  test('amostra pequena não gera índice', () {
    expect(peFrioIndex(aprovViu: 50, aprovNaoViu: 40, gamesViu: 4, gamesNaoViu: 30), isNull);
    expect(peFrioIndex(aprovViu: 50, aprovNaoViu: 40, gamesViu: 5, gamesNaoViu: 5), 10);
    expect(aproveitamento(wins: 0, draws: 0, games: 0), isNull);
  });

  test('faixas do veredito', () {
    expect({for (final i in [-20, -15, -14, -5, -4, 0, 4, 5, 14, 15, 30]) i: verdictFor(i)}, {
      -20: Verdict.confirmado, -15: Verdict.confirmado, -14: Verdict.suspeito, -5: Verdict.suspeito,
      -4: Verdict.neutro, 0: Verdict.neutro, 4: Verdict.neutro, 5: Verdict.quenteTeste,
      14: Verdict.quenteTeste, 15: Verdict.quenteOficial, 30: Verdict.quenteOficial,
    });
  });

  test('sinal formatado', () {
    expect(signed(-23), '−23');
    expect(signed(7), '+7');
    expect(signed(0), '0');
  });
}
