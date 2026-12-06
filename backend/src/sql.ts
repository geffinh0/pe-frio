// Trechos de SQL reutilizados. $1 é sempre o id de quem está vendo (viewer).

// Bloqueio some nos dois sentidos; silenciar só esconde do silenciador.
export const visible = (author: string) => `not exists (
  select 1 from blocks b
  where (b.blocker_id = $1 and b.blocked_id = ${author})
     or (b.blocker_id = ${author} and b.blocked_id = $1 and not b.muted_only))`;

// Bloqueio "de verdade" (ignora silenciar): usado em perfis e interações diretas.
export const notBlocked = (author: string) => `not exists (
  select 1 from blocks b
  where (b.blocker_id = $1 and b.blocked_id = ${author} and not b.muted_only)
     or (b.blocker_id = ${author} and b.blocked_id = $1 and not b.muted_only))`;

const teamJson = (a: string) => `json_build_object('id',${a}.id,'name',${a}.name,'short_name',${a}.short_name,'crest_url',${a}.crest_url)`;

export const MATCH_JSON = `json_build_object('id',m.id,'kickoff_at',m.kickoff_at,'status',effective_status(m.status, m.kickoff_at),'matchday',m.matchday,
  'home_score',m.home_score,'away_score',m.away_score,'competition',c.name,'season',c.season,
  'home',${teamJson('ht')},'away',${teamJson('awt')})`;

// Palpite de quem está vendo ($1) neste jogo (m.id)
export const MY_PREDICTION = `(select json_build_object('pick',pr.pick,'home_goals',pr.home_goals,'away_goals',pr.away_goals,'points',pr.points)
  from predictions pr where pr.match_id = m.id and pr.user_id = $1)`;

export const MATCH_FROM = `matches m join competitions c on c.id = m.competition_id
  join teams ht on ht.id = m.home_team_id join teams awt on awt.id = m.away_team_id`;

export const LOG_COLS = `wl.id, wl.rating, wl.review, wl.watched_where, wl.watched_how, wl.is_late,
  wl.likes_count, wl.comments_count, wl.created_at,
  exists(select 1 from likes l where l.watch_log_id = wl.id and l.user_id = $1) as liked_by_me,
  json_build_object('id',u.id,'username',u.username,'display_name',u.display_name,'avatar_url',u.avatar_url) as author,
  ${MATCH_JSON} as match`;

export const LOG_FROM = `watch_logs wl join profiles u on u.id = wl.user_id
  join matches m on m.id = wl.match_id join competitions c on c.id = m.competition_id
  join teams ht on ht.id = m.home_team_id join teams awt on awt.id = m.away_team_id`;

// Paginação por cursor "iso|id" (created_at desc, id desc)
export function parseCursor(c?: string): [string, string] | null {
  if (!c) return null;
  const [t, id] = c.split('|');
  if (!t || !id || Number.isNaN(Date.parse(t))) return null;
  return [t, id];
}
export const makeCursor = (row: { created_at: Date | string; id: string }) =>
  `${new Date(row.created_at).toISOString()}|${row.id}`;
