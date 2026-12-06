import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { requireAuth } from '../auth.js';
import { notFound, intId } from '../http.js';
import { q, q1, tx } from '../db.js';
import { LOG_COLS, LOG_FROM, MATCH_FROM, MATCH_JSON, MY_PREDICTION, visible } from '../sql.js';

const MIN_VOTES = 3; // votos mínimos para craque/bagre da torcida

export async function footballRoutes(app: FastifyInstance) {
  app.addHook('preHandler', requireAuth);

  app.get('/teams', async () => q('select id, name, short_name, crest_url, slug from teams order by name'));

  app.get('/competitions', async () => q('select id, name, season, type from competitions order by season desc, name'));

  // Lista de jogos: por campeonato/rodada/time/status/intervalo. Padrão: rodada mais recente com jogos.
  app.get('/matches', async (req) => {
    const f = z.object({
      competition_id: intId.optional(), matchday: z.coerce.number().int().optional(),
      team_id: intId.optional(), season: z.coerce.number().int().optional(),
      status: z.enum(['scheduled', 'live', 'finished', 'postponed']).optional(),
      from: z.string().datetime().optional(), to: z.string().datetime().optional(),
      limit: z.coerce.number().int().min(1).max(400).default(100),
    }).parse(req.query);
    return q(
      `select ${MATCH_JSON} as match, ${MY_PREDICTION} as my_prediction,
              (select l.id from watch_logs l where l.match_id = m.id and l.user_id = $1) as my_log_id,
              (select count(*) from watch_logs l where l.match_id = m.id and l.user_id in
                 (select followed_id from follows where follower_id = $1)) as friends_watched
       from ${MATCH_FROM}
       where ($2::bigint is null or m.competition_id = $2)
         and ($3::int is null or m.matchday = $3)
         and ($4::bigint is null or m.home_team_id = $4 or m.away_team_id = $4)
         and ($5::int is null or c.season = $5)
         and ($6::text is null or effective_status(m.status, m.kickoff_at) = $6)
         and ($7::timestamptz is null or m.kickoff_at >= $7)
         and ($8::timestamptz is null or m.kickoff_at <= $8)
       order by m.kickoff_at desc limit $9`,
      [req.userId, f.competition_id ?? null, f.matchday ?? null, f.team_id ?? null, f.season ?? null,
       f.status ?? null, f.from ?? null, f.to ?? null, f.limit]);
  });

  // Cartão do topo do Início: jogo do time do coração que está rolando ou acabou há pouco (≤48h)
  app.get('/matches/current', async (req) => {
    const row = await q1(
      `select ${MATCH_JSON} as match,
              (select l.id from watch_logs l where l.match_id = m.id and l.user_id = $1) as my_log_id
       from ${MATCH_FROM} join profiles p on p.id = $1
       where (m.home_team_id = p.favorite_team_id or m.away_team_id = p.favorite_team_id)
         and (effective_status(m.status, m.kickoff_at) = 'live' or (m.status = 'finished' and m.finished_at > now() - interval '48 hours'))
       order by m.kickoff_at desc limit 1`, [req.userId]);
    return row ?? null;
  });

  // Próximo jogo do time do coração (ainda dá tempo de palpitar), para o cartão do Início
  app.get('/matches/next', async (req) => {
    const row = await q1(
      `select ${MATCH_JSON} as match, ${MY_PREDICTION} as my_prediction
       from ${MATCH_FROM} join profiles p on p.id = $1
       where (m.home_team_id = p.favorite_team_id or m.away_team_id = p.favorite_team_id)
         and m.status = 'scheduled' and m.kickoff_at > now()
       order by m.kickoff_at asc limit 1`, [req.userId]);
    return row ?? null;
  });

  app.get('/matches/:id', async (req) => {
    const { id } = z.object({ id: intId }).parse(req.params);
    const row = await q1(
      `select ${MATCH_JSON} as match, coalesce(s.logs, 0) as logs, s.avg_rating
       from ${MATCH_FROM} left join match_stats s on s.match_id = m.id where m.id = $1`, [id]);
    if (!row) throw notFound('Jogo');

    const boletim = await q(
      `select pl.id as player_id, pl.name, pl.position, pl.photo_url, li.team_id, li.role,
              ps.avg_score, coalesce(ps.votes, 0) as votes
       from lineups li join players pl on pl.id = li.player_id
       left join player_match_stats ps on ps.match_id = li.match_id and ps.player_id = li.player_id
       where li.match_id = $1
       order by li.team_id, case li.role when 'titular' then 0 when 'reserva' then 1 else 2 end, pl.name`, [id]);
    const voted = boletim.filter((b: any) => b.votes >= MIN_VOTES && b.role !== 'tecnico');
    const craque = voted.length ? voted.reduce((a: any, b: any) => (b.avg_score > a.avg_score ? b : a)) : null;
    const bagre = voted.length > 1 ? voted.reduce((a: any, b: any) => (b.avg_score < a.avg_score ? b : a)) : null;

    const friends = await q(
      `select u.id, u.username, u.display_name, u.avatar_url, wl.rating
       from watch_logs wl join profiles u on u.id = wl.user_id
       where wl.match_id = $2 and wl.is_hidden = false
         and wl.user_id in (select followed_id from follows where follower_id = $1) and ${visible('wl.user_id')}
       order by wl.created_at desc limit 30`, [req.userId, id]);

    const reviews = await q(
      `select ${LOG_COLS} from ${LOG_FROM}
       where wl.match_id = $2 and wl.review is not null and wl.is_hidden = false and ${visible('wl.user_id')}
       order by wl.likes_count desc, wl.created_at desc limit 5`, [req.userId, id]);

    const mine = await q1('select * from watch_logs where match_id=$2 and user_id=$1', [req.userId, id]);
    const myRatings = await q('select player_id, score from player_ratings where match_id=$2 and user_id=$1', [req.userId, id]);

    // Palpites: o seu aparece sempre; os dos outros só depois do apito inicial (ninguém copia ninguém)
    const m = (row as any).match;
    const open = m.status === 'scheduled' && new Date(m.kickoff_at).getTime() > Date.now();
    const myPrediction = await q1(
      'select pick, home_goals, away_goals, points from predictions where match_id=$2 and user_id=$1', [req.userId, id]);
    let crowd = null, friendsPredictions: unknown[] = [];
    if (!open) {
      crowd = await q1(
        `select count(*) filter (where pick='home')::int as home, count(*) filter (where pick='draw')::int as draw,
                count(*) filter (where pick='away')::int as away, count(*)::int as total
         from predictions where match_id = $1`, [id]);
      friendsPredictions = await q(
        `select u.id, u.username, u.display_name, u.avatar_url, pr.pick, pr.home_goals, pr.away_goals, pr.points
         from predictions pr join profiles u on u.id = pr.user_id
         where pr.match_id = $2 and pr.user_id in (select followed_id from follows where follower_id = $1)
           and ${visible('pr.user_id')}
         order by pr.points desc nulls last, u.username limit 30`, [req.userId, id]);
    }

    return {
      ...row, boletim, craque, bagre, friends, reviews, my_log: mine ?? null, my_player_ratings: myRatings,
      can_predict: open, my_prediction: myPrediction ?? null, crowd, friends_predictions: friendsPredictions,
    };
  });

  // Nota dos jogadores (0 a 10, passo de 0,5). Substitui as notas anteriores do usuário nesse jogo.
  app.put('/matches/:id/ratings', async (req) => {
    const { id } = z.object({ id: intId }).parse(req.params);
    const body = z.object({
      ratings: z.array(z.object({
        player_id: z.number().int().positive(),
        score: z.number().min(0).max(10).refine((v) => Number.isInteger(v * 2), 'use passos de 0,5'),
      })).max(60),
    }).parse(req.body);
    await tx(async (c) => {
      for (const r of body.ratings) {
        await q(`insert into player_ratings (user_id, match_id, player_id, score) values ($1,$2,$3,$4)
                 on conflict (user_id, match_id, player_id) do update set score = excluded.score`,
          [req.userId, id, r.player_id, r.score], c);
      }
    });
    return { saved: body.ratings.length };
  });

  // Onboarding: "quais jogos desta temporada você viu?" — marca vários de uma vez (retroativo)
  app.post('/logs/import', async (req) => {
    const b = z.object({
      match_ids: z.array(z.number().int().positive()).min(1).max(400),
      watched_where: z.enum(['stadium', 'tv', 'streaming', 'bar', 'radio']).default('tv'),
    }).parse(req.body);
    const rows = await q(
      `insert into watch_logs (user_id, match_id, watched_where, is_import)
       select $1, m.id, $3, true from matches m where m.id = any($2::bigint[]) and effective_status(m.status, m.kickoff_at) in ('live','finished')
       on conflict (user_id, match_id) do nothing returning id`,
      [req.userId, b.match_ids, b.watched_where]);
    return { imported: rows.length };
  });
}
