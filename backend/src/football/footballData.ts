import { config } from '../config.js';
import { tx } from '../db.js';
import { q, q1 } from '../db.js';

const BASE = 'https://api.football-data.org/v4';

export interface FdMatch {
  id: number; utcDate: string; status: string; matchday?: number | null;
  homeTeam: { id: number; name: string; shortName?: string; tla?: string; crest?: string };
  awayTeam: { id: number; name: string; shortName?: string; tla?: string; crest?: string };
  score?: {
    fullTime?: { home: number | null; away: number | null };
    penalties?: { home: number | null; away: number | null } | null;
  };
}
export interface FdPayload {
  competition: { id: number; name: string; code: string };
  filters?: { season?: string };
  matches: FdMatch[];
}

export function mapStatus(s: string): 'scheduled' | 'live' | 'finished' | 'postponed' {
  if (s === 'IN_PLAY' || s === 'PAUSED' || s === 'LIVE') return 'live';
  if (s === 'FINISHED' || s === 'AWARDED') return 'finished';
  if (s === 'POSTPONED' || s === 'SUSPENDED' || s === 'CANCELLED') return 'postponed';
  return 'scheduled';
}

export const slugify = (s: string) =>
  s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

// Placar de tempo normal + prorrogação. Se a API incluir os pênaltis no fullTime, desconta.
export function regularScore(m: FdMatch): [number | null, number | null] {
  const ft = m.score?.fullTime;
  if (!ft || ft.home == null || ft.away == null) return [null, null];
  const p = m.score?.penalties;
  return [ft.home - (p?.home ?? 0), ft.away - (p?.away ?? 0)];
}

/** Grava clubes, campeonato e jogos de um payload da football-data.org. Idempotente. */
export async function upsertPayload(payload: FdPayload, season?: number) {
  const yr = season ?? Number(payload.filters?.season ?? new Date().getFullYear());
  return tx(async (c) => {
    const comp = await q1<{ id: number }>(
      `insert into competitions (external_id, name, season, type) values ($1,$2,$3,'liga')
       on conflict (external_id) do update set name = excluded.name, season = excluded.season returning id`,
      [`${payload.competition.code}-${yr}`, payload.competition.name, yr], c);
    const teamIds = new Map<number, number>();
    const teamId = async (t: FdMatch['homeTeam']) => {
      if (teamIds.has(t.id)) return teamIds.get(t.id)!;
      const slug = slugify(t.shortName || t.name);
      const row = await q1<{ id: number }>(
        `insert into teams (external_id, name, short_name, crest_url, slug) values ($1,$2,$3,$4,$5)
         on conflict (external_id) do update set name = excluded.name, short_name = excluded.short_name, crest_url = excluded.crest_url
         returning id`,
        [String(t.id), t.shortName || t.name, (t.tla || t.shortName || t.name).slice(0, 4).toUpperCase(), t.crest ?? null,
         // slug é único: se outro clube já usa, acrescenta o id da API
         (await q1('select 1 from teams where slug=$1 and external_id<>$2', [slug, String(t.id)], c)) ? `${slug}-${t.id}` : slug], c);
      teamIds.set(t.id, row!.id);
      return row!.id;
    };
    let n = 0;
    for (const m of payload.matches) {
      const [hs, as] = regularScore(m);
      const status = mapStatus(m.status);
      await q(
        `insert into matches (external_id, competition_id, home_team_id, away_team_id, kickoff_at, status, home_score, away_score, matchday)
         values ($1,$2,$3,$4,$5,$6,$7,$8,$9)
         on conflict (external_id) do update set kickoff_at = excluded.kickoff_at, status = excluded.status,
           home_score = excluded.home_score, away_score = excluded.away_score, matchday = excluded.matchday`,
        [`fd-${m.id}`, comp!.id, await teamId(m.homeTeam), await teamId(m.awayTeam), m.utcDate, status,
         status === 'scheduled' ? null : hs, status === 'scheduled' ? null : as, m.matchday ?? null], c);
      n++;
    }
    return n;
  });
}

async function fd(path: string): Promise<FdPayload> {
  const res = await fetch(BASE + path, { headers: { 'X-Auth-Token': config.footballDataToken } });
  if (res.status === 429) throw new Error('football-data.org: limite de chamadas (429)');
  if (!res.ok) throw new Error(`football-data.org ${res.status} em ${path}`);
  return (await res.json()) as FdPayload;
}

/** Uma vez por dia: calendário da temporada inteira (1 chamada por competição). */
export async function syncCalendar(code: string) {
  return upsertPayload(await fd(`/competitions/${code}/matches`));
}
/** Em dia de jogo: só os jogos de hoje e de amanhã. */
export async function syncToday(code: string) {
  const d = (off: number) => new Date(Date.now() + off * 864e5).toISOString().slice(0, 10);
  return upsertPayload(await fd(`/competitions/${code}/matches?dateFrom=${d(-1)}&dateTo=${d(1)}`));
}
