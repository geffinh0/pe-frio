// Agendador econômico da API de futebol.
//
// Princípio: o app e o worker NUNCA consultam a API "ao vivo". O Pé-Frio só precisa do resultado final
// (placar ao vivo ficou de fora de propósito), então gastamos uma chamada apenas quando há motivo:
//
//   • calendário da temporada: 1 chamada a cada 24 h por campeonato (pega remarcações e resultados antigos);
//   • resultados: só quando existe jogo que PROVAVELMENTE já acabou (começou há ≥ 100 min) e ainda consta como
//     pendente. Uma chamada devolve todos os jogos da janela. Repete a cada 10 min até todos terminarem
//     (a cada 20 min se algum está pendente há mais de 4 h);
//   • dia sem jogo = zero chamadas; o tique de 60 s abaixo só consulta o banco local;
//   • teto diário de chamadas (API_DAILY_BUDGET) e pausa automática após erro / limite (429).
//
// Em uma rodada típica do Brasileirão isso dá ~2–3 chamadas por horário de jogo, ~10 por dia de rodada.
import { q1, q } from '../db.js';

export interface SyncDeps {
  now(): Date;
  /** Baixa o calendário inteiro da temporada e grava. Devolve quantos jogos. */
  calendar(code: string): Promise<number>;
  /** Baixa os jogos de ontem a amanhã e grava. Devolve quantos jogos. */
  results(code: string): Promise<number>;
}

export interface SyncConfig {
  codes: string[];
  provider?: string;
  dailyBudget: number;
  calendarEveryHours: number;
  resultsEveryMin: number;
  slowResultsEveryMin: number;
  /** minutos depois do apito inicial em que um jogo "pode ter acabado" */
  finishAfterMin: number;
}

export const defaultSyncConfig = (codes: string[], dailyBudget: number): SyncConfig => ({
  codes, dailyBudget, calendarEveryHours: 24, resultsEveryMin: 10, slowResultsEveryMin: 20, finishAfterMin: 100,
});

const provider = (c: SyncConfig) => c.provider ?? 'football-data';
const day = (d: Date) => d.toISOString().slice(0, 10);

async function getState(key: string): Promise<string | null> {
  return (await q1<{ value: string }>('select value from sync_state where key=$1', [key]))?.value ?? null;
}
async function setState(key: string, value: string, now: Date) {
  await q(`insert into sync_state (key, value, updated_at) values ($1,$2,$3)
           on conflict (key) do update set value = excluded.value, updated_at = excluded.updated_at`, [key, value, now]);
}
const minutesSince = (iso: string | null, now: Date) => (iso ? (now.getTime() - Date.parse(iso)) / 60000 : Infinity);

export async function callsToday(now: Date, prov = 'football-data'): Promise<number> {
  return (await q1<{ calls: number }>('select calls from api_calls where day=$1 and provider=$2', [day(now), prov]))?.calls ?? 0;
}
async function recordCall(now: Date, prov: string) {
  await q(`insert into api_calls (day, provider, calls, last_call_at) values ($1,$2,1,$3)
           on conflict (day, provider) do update set calls = api_calls.calls + 1, last_call_at = excluded.last_call_at`,
    [day(now), prov, now]);
}

/** Um tique (rode a cada ~60 s). Retorna o que foi feito, para log e testes. */
export async function syncTick(deps: SyncDeps, cfg: SyncConfig): Promise<string[]> {
  const did: string[] = [];
  const prov = provider(cfg);

  for (const code of cfg.codes) {
    const now = deps.now();
    const pausedUntil = await getState(`pause:${code}`);
    if (pausedUntil && Date.parse(pausedUntil) > now.getTime()) continue;

    // 1) calendário (também traz resultados antigos, então zera o relógio dos resultados)
    const calendarDue = minutesSince(await getState(`calendar:${code}`), now) >= cfg.calendarEveryHours * 60;
    // 2) resultados
    const pending = await q1<{ n: number; oldest: Date | null }>(
      `select count(*)::int as n, min(m.kickoff_at) as oldest
       from matches m join competitions c on c.id = m.competition_id
       where c.external_id like $1 and m.status in ('scheduled','live')
         and m.kickoff_at <= $2::timestamptz - make_interval(mins => $3)
         and m.kickoff_at >  $2::timestamptz - interval '8 hours'`,
      [`${code}-%`, now, cfg.finishAfterMin]);
    let resultsDue = false;
    if (pending && pending.n > 0 && pending.oldest) {
      const slow = now.getTime() - new Date(pending.oldest).getTime() > 4 * 3600e3;
      resultsDue = minutesSince(await getState(`results:${code}`), now) >= (slow ? cfg.slowResultsEveryMin : cfg.resultsEveryMin);
    }

    const kind = calendarDue ? 'calendar' : resultsDue ? 'results' : null;
    if (!kind) continue;

    if ((await callsToday(now, prov)) >= cfg.dailyBudget) {
      did.push(`${code}: orçamento diário de ${cfg.dailyBudget} chamadas esgotado, adiando ${kind}`);
      continue;
    }

    try {
      await recordCall(now, prov); // conta antes: uma chamada que falha também gasta cota
      const n = await (kind === 'calendar' ? deps.calendar(code) : deps.results(code));
      await setState(`${kind === 'calendar' ? 'calendar' : 'results'}:${code}`, now.toISOString(), now);
      if (kind === 'calendar') await setState(`results:${code}`, now.toISOString(), now);
      did.push(`${code}: ${kind} ok (${n} jogos)`);
    } catch (e) {
      const msg = (e as Error).message;
      const mins = msg.includes('429') ? 15 : 5; // limite estourado: espera mais
      await setState(`pause:${code}`, new Date(now.getTime() + mins * 60000).toISOString(), now);
      did.push(`${code}: ${kind} falhou (${msg}); nova tentativa em ${mins} min`);
    }
  }
  return did;
}
