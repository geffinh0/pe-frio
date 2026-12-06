import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { requireAuth } from '../auth.js';
import { HttpError, notFound, username, cursorSchema, limitSchema, intId, uuid } from '../http.js';
import { q, q1, tx } from '../db.js';
import { LOG_COLS, LOG_FROM, MATCH_FROM, MATCH_JSON, makeCursor, notBlocked, parseCursor, visible } from '../sql.js';

const PROFILE_COLS = `p.id, p.username, p.display_name, p.avatar_url, p.bio, p.favorite_team_id,
  p.followers_count, p.following_count, p.logs_count, p.created_at`;

async function findUser(name: string, viewer: string) {
  const u = await q1(`select ${PROFILE_COLS} from profiles p where p.username = $2 and ${notBlocked('p.id')}`, [viewer, name]);
  if (!u) throw notFound('Torcedor');
  return u;
}

const round0 = (v: unknown) => (v == null ? null : Math.round(Number(v)));

/** Índice Pé-Frio do perfil: presença (assistir), palpite, total (média dos dois) e o bolão da temporada. */
async function peFrioOf(userId: string, season?: number) {
  const r = await q1(
    `select tt.season, tt.team_id, t.short_name as team,
            tt.indice_total, tt.componentes, pe_frio_verdict(tt.indice_total) as verdict_total,
            pf.jogos_viu, pf.jogos_nao_viu, pf.aprov_viu, pf.aprov_nao_viu, pf.indice as indice_presenca,
            coalesce(pf.amostra_ok, false) as amostra_presenca,
            pa.jogos_vitoria, pa.jogos_outros, pa.aprov_vitoria, pa.aprov_outros, pa.indice_palpite,
            pa.vitorias_palpitadas, pa.jogos_palpitados, coalesce(pa.amostra_ok_palpite, false) as amostra_palpite,
            ps.palpites, ps.exatos, ps.acertos, ps.pontos
     from pe_frio_total tt join teams t on t.id = tt.team_id
     left join pe_frio pf on pf.user_id = tt.user_id and pf.team_id = tt.team_id and pf.season = tt.season
     left join palpite_frio pa on pa.user_id = tt.user_id and pa.team_id = tt.team_id and pa.season = tt.season
     left join prediction_stats ps on ps.user_id = tt.user_id and ps.season = tt.season
     where tt.user_id = $1 and ($2::int is null or tt.season = $2)
     order by tt.season desc limit 1`, [userId, season ?? null]);
  if (!r) return null;
  const verdict = async (i: number | null) => (i == null ? null : (await q1<{ v: string }>('select pe_frio_verdict($1::int) as v', [i]))!.v);
  return {
    season: r.season, team_id: r.team_id, team: r.team,
    total: { indice: r.indice_total, verdict: r.verdict_total, componentes: r.componentes,
             hint: r.componentes ? null : 'Amostra pequena, continue registrando e palpitando' },
    presenca: {
      indice: r.amostra_presenca ? r.indice_presenca : null, verdict: await verdict(r.amostra_presenca ? r.indice_presenca : null),
      aprov_viu: round0(r.aprov_viu), aprov_nao_viu: round0(r.aprov_nao_viu),
      jogos_viu: r.jogos_viu ?? 0, jogos_nao_viu: r.jogos_nao_viu ?? 0, amostra_ok: r.amostra_presenca,
      hint: r.amostra_presenca ? null : 'Registre pelo menos 5 jogos vistos e 5 não vistos',
    },
    palpite: r.jogos_vitoria == null ? null : {
      indice: r.amostra_palpite ? r.indice_palpite : null, verdict: await verdict(r.amostra_palpite ? r.indice_palpite : null),
      aprov_vitoria: round0(r.aprov_vitoria), aprov_outros: round0(r.aprov_outros),
      jogos_vitoria: r.jogos_vitoria, jogos_outros: r.jogos_outros, vitorias_palpitadas: r.vitorias_palpitadas,
      amostra_ok: r.amostra_palpite,
      hint: r.amostra_palpite ? null : 'Palpite vitória do seu time em pelo menos 5 jogos (e tenha 5 outros jogos) para medir',
    },
    bolao: {
      palpites: r.palpites ?? 0, exatos: r.exatos ?? 0, acertos: r.acertos ?? 0, pontos: r.pontos ?? 0,
      aproveitamento: r.palpites ? Math.round((100 * r.acertos) / r.palpites) : null,
    },
  };
}

export async function socialRoutes(app: FastifyInstance) {
  app.addHook('preHandler', requireAuth);

  // ───────── Perfil público
  app.get('/users/:username', async (req) => {
    const { username: name } = z.object({ username }).parse(req.params);
    const { season } = z.object({ season: z.coerce.number().int().optional() }).parse(req.query);
    const u = await findUser(name, req.userId);
    const [followed, pe] = await Promise.all([
      q1('select 1 from follows where follower_id=$1 and followed_id=$2', [req.userId, u.id]),
      peFrioOf(u.id, season),
    ]);
    return { ...u, is_me: u.id === req.userId, followed_by_me: !!followed, pe_frio: pe };
  });

  app.get('/users/:username/logs', async (req) => {
    const { username: name } = z.object({ username }).parse(req.params);
    const f = z.object({ tab: z.enum(['diary', 'reviews']).default('diary'), cursor: cursorSchema, limit: limitSchema }).parse(req.query);
    const u = await findUser(name, req.userId);
    const cur = parseCursor(f.cursor);
    const rows = await q(
      `select ${LOG_COLS} from ${LOG_FROM}
       where wl.user_id = $2 and wl.is_hidden = false
         and ($3::text = 'diary' or wl.review is not null)
         and ($4::timestamptz is null or (wl.created_at, wl.id) < ($4, $5::uuid))
       order by wl.created_at desc, wl.id desc limit $6`,
      [req.userId, u.id, f.tab, cur?.[0] ?? null, cur?.[1] ?? null, f.limit + 1]);
    return page(rows, f.limit);
  });

  for (const kind of ['followers', 'following'] as const) {
    app.get(`/users/:username/${kind}`, async (req) => {
      const { username: name } = z.object({ username }).parse(req.params);
      const f = z.object({ limit: limitSchema, offset: z.coerce.number().int().min(0).default(0) }).parse(req.query);
      const u = await findUser(name, req.userId);
      const [self, other] = kind === 'followers' ? ['followed_id', 'follower_id'] : ['follower_id', 'followed_id'];
      return q(
        `select ${PROFILE_COLS}, exists(select 1 from follows x where x.follower_id = $1 and x.followed_id = p.id) as followed_by_me
         from follows fl join profiles p on p.id = fl.${other}
         where fl.${self} = $2 and ${visible('p.id')}
         order by fl.created_at desc limit $3 offset $4`, [req.userId, u.id, f.limit, f.offset]);
    });
  }

  app.put('/users/:username/follow', async (req) => {
    const { username: name } = z.object({ username }).parse(req.params);
    const u = await findUser(name, req.userId);
    if (u.id === req.userId) throw new HttpError(422, 'rule_violation', 'Você não pode seguir a si mesmo.');
    await q('insert into follows (follower_id, followed_id) values ($1,$2) on conflict do nothing', [req.userId, u.id]);
    return { followed_by_me: true };
  });
  app.delete('/users/:username/follow', async (req) => {
    const { username: name } = z.object({ username }).parse(req.params);
    const u = await q1('select id from profiles where username=$1', [name]);
    if (u) await q('delete from follows where follower_id=$1 and followed_id=$2', [req.userId, u.id]);
    return { followed_by_me: false };
  });

  // Sugestões: torcedores do mesmo clube que você ainda não segue (mais seguidos primeiro)
  app.get('/suggestions', async (req) => q(
    `select ${PROFILE_COLS}, false as followed_by_me
     from profiles me join profiles p on p.favorite_team_id = me.favorite_team_id and p.id <> me.id
     where me.id = $1 and ${visible('p.id')}
       and not exists (select 1 from follows f where f.follower_id = $1 and f.followed_id = p.id)
     order by p.followers_count desc, p.logs_count desc limit 20`, [req.userId]));

  // ───────── Feed
  app.get('/feed', async (req) => {
    const f = z.object({
      tab: z.enum(['following', 'hot']).default('following'),
      cursor: cursorSchema, limit: limitSchema,
      team_id: intId.optional(), offset: z.coerce.number().int().min(0).default(0),
    }).parse(req.query);

    if (f.tab === 'following') {
      const cur = parseCursor(f.cursor);
      const rows = await q(
        `select ${LOG_COLS} from ${LOG_FROM}
         where wl.is_hidden = false and wl.is_import = false and ${visible('wl.user_id')}
           and (wl.user_id = $1 or wl.user_id in (select followed_id from follows where follower_id = $1))
           and ($2::timestamptz is null or (wl.created_at, wl.id) < ($2, $3::uuid))
         order by wl.created_at desc, wl.id desc limit $4`,
        [req.userId, cur?.[0] ?? null, cur?.[1] ?? null, f.limit + 1]);
      const follows = await q1('select 1 from follows where follower_id=$1 limit 1', [req.userId]);
      return { ...page(rows, f.limit), follows_anyone: !!follows };
    }

    // "Em alta": resenhas mais curtidas da última semana (por padrão, do seu clube)
    const rows = await q(
      `select ${LOG_COLS} from ${LOG_FROM}
       join profiles me on me.id = $1
       where wl.is_hidden = false and wl.is_import = false and wl.review is not null
         and wl.created_at > now() - interval '7 days' and ${visible('wl.user_id')}
         and (coalesce($2::bigint, me.favorite_team_id) is null
              or coalesce($2::bigint, me.favorite_team_id) in (m.home_team_id, m.away_team_id))
       order by wl.likes_count desc, wl.created_at desc limit $3 offset $4`,
      [req.userId, f.team_id ?? null, f.limit + 1, f.offset]);
    const more = rows.length > f.limit;
    return { items: rows.slice(0, f.limit), next_offset: more ? f.offset + f.limit : null };
  });

  // ───────── Rankings
  // metric: total (média de presença e palpite), presenca ou palpite. Registros tardios ficam fora da presença.
  app.get('/rankings/pe-frio', async (req) => {
    const f = z.object({
      scope: z.enum(['friends', 'team']).default('friends'), team_id: intId.optional(),
      metric: z.enum(['total', 'presenca', 'palpite']).default('total'),
    }).parse(req.query);
    const team = f.team_id ?? (await q1('select favorite_team_id from profiles where id=$1', [req.userId]))?.favorite_team_id ?? null;
    return q(
      `with r as (
         select tt.user_id, tt.team_id, tt.indice_presenca_ranking, tt.indice_palpite,
                case $4::text when 'presenca' then tt.indice_presenca_ranking
                              when 'palpite' then tt.indice_palpite
                              else tt.indice_total_ranking end as indice
         from pe_frio_total tt where tt.season = (select max(season) from pe_frio_total)
       )
       select p.id, p.username, p.display_name, p.avatar_url, t.short_name as team,
              r.indice, r.indice_presenca_ranking as presenca, r.indice_palpite as palpite,
              pe_frio_verdict(r.indice) as verdict
       from r join profiles p on p.id = r.user_id join teams t on t.id = r.team_id
       where r.indice is not null and ${visible('p.id')}
         and ( ($2::text = 'friends' and (p.id = $1 or p.id in (select followed_id from follows where follower_id = $1)))
            or ($2::text = 'team' and r.team_id = $3) )
       order by r.indice asc, p.username limit 50`, [req.userId, f.scope, team, f.metric]);
  });

  // Bolão: pontos de palpites na temporada (5 placar exato, 3 resultado)
  app.get('/rankings/bolao', async (req) => {
    const f = z.object({ scope: z.enum(['friends', 'team', 'global']).default('friends') }).parse(req.query);
    const me = await q1('select favorite_team_id from profiles where id=$1', [req.userId]);
    return q(
      `select p.id, p.username, p.display_name, p.avatar_url, t.short_name as team,
              ps.pontos, ps.exatos, ps.acertos, ps.palpites
       from prediction_stats ps join profiles p on p.id = ps.user_id left join teams t on t.id = p.favorite_team_id
       where ps.season = (select max(season) from prediction_stats) and ps.palpites > 0 and ${visible('p.id')}
         and ( $2::text = 'global'
            or ($2::text = 'friends' and (p.id = $1 or p.id in (select followed_id from follows where follower_id = $1)))
            or ($2::text = 'team' and p.favorite_team_id = $3) )
       order by ps.pontos desc, ps.exatos desc, ps.palpites asc, p.username limit 50`,
      [req.userId, f.scope, me?.favorite_team_id ?? null]);
  });

  app.get('/rankings/players', async (req) => {
    const f = z.object({ competition_id: intId.optional(), matchday: z.coerce.number().int().optional() }).parse(req.query);
    const comp = f.competition_id ?? (await q1(`select id from competitions where type='liga' order by season desc, id limit 1`))?.id;
    if (!comp) return { matchday: null, players: [] };
    const day = f.matchday ?? (await q1(`select max(matchday) as d from matches where competition_id=$1 and status='finished'`, [comp]))?.d;
    const players = await q(
      `select pl.id, pl.name, pl.position, pl.photo_url, t.short_name as team, ps.avg_score, ps.votes, m.id as match_id
       from player_match_stats ps join matches m on m.id = ps.match_id
       join players pl on pl.id = ps.player_id join teams t on t.id = pl.team_id
       where m.competition_id = $1 and m.matchday = $2 and ps.votes >= 3
       order by ps.avg_score desc, ps.votes desc limit 20`, [comp, day ?? null]);
    return { competition_id: comp, matchday: day ?? null, players };
  });

  // ───────── Busca
  app.get('/search', async (req) => {
    const { q: term } = z.object({ q: z.string().trim().min(2).max(40) }).parse(req.query);
    const like = `%${term.toLowerCase().replace(/[\\%_]/g, (c) => '\\' + c)}%`;
    const [users, teams, matches] = await Promise.all([
      q(`select ${PROFILE_COLS} from profiles p
         where (lower(p.username) like $2 or lower(p.display_name) like $2) and ${notBlocked('p.id')}
         order by p.followers_count desc limit 15`, [req.userId, like]),
      q(`select id, name, short_name, crest_url, slug from teams
         where lower(name) like $1 or lower(short_name) like $1 order by name limit 10`, [like]),
      q(`select ${MATCH_JSON} as match from ${MATCH_FROM}
         where (lower(ht.name) like $1 or lower(awt.name) like $1) and effective_status(m.status, m.kickoff_at) in ('live','finished')
         order by m.kickoff_at desc limit 15`, [like]),
    ]);
    return { users, teams, matches };
  });

  // ───────── Notificações
  app.get('/notifications', async (req) => {
    const f = z.object({ cursor: cursorSchema, limit: limitSchema }).parse(req.query);
    const cur = parseCursor(f.cursor);
    const rows = await q(
      `select n.id, n.type, n.read_at, n.created_at, n.watch_log_id, n.match_id,
              (select pr.points from predictions pr where pr.user_id = n.user_id and pr.match_id = n.match_id and n.type = 'prediction') as points,
              case when a.id is null then null else
                json_build_object('id',a.id,'username',a.username,'display_name',a.display_name,'avatar_url',a.avatar_url) end as actor,
              (select json_build_object('home',ht.short_name,'away',awt.short_name,'home_score',m.home_score,'away_score',m.away_score)
                 from matches m join teams ht on ht.id = m.home_team_id join teams awt on awt.id = m.away_team_id
                 where m.id = coalesce(n.match_id, (select match_id from watch_logs where id = n.watch_log_id))) as match
       from notifications n left join profiles a on a.id = n.actor_id
       where n.user_id = $1 and (n.actor_id is null or ${visible('n.actor_id')})
         and ($2::timestamptz is null or (n.created_at, n.id) < ($2, $3::uuid))
       order by n.created_at desc, n.id desc limit $4`,
      [req.userId, cur?.[0] ?? null, cur?.[1] ?? null, f.limit + 1]);
    const unread = await q1('select count(*)::int as n from notifications where user_id=$1 and read_at is null', [req.userId]);
    return { ...page(rows, f.limit), unread_count: unread?.n ?? 0 };
  });

  app.post('/notifications/read', async (req) => {
    const b = z.object({ ids: z.array(uuid).max(200).optional() }).parse(req.body ?? {});
    await q(`update notifications set read_at = now() where user_id = $1 and read_at is null and ($2::uuid[] is null or id = any($2::uuid[]))`,
      [req.userId, b.ids ?? null]);
    return { ok: true };
  });

  // ───────── Segurança da comunidade
  app.get('/blocks', async (req) => q(
    `select p.id, p.username, p.display_name, p.avatar_url, b.muted_only
     from blocks b join profiles p on p.id = b.blocked_id where b.blocker_id = $1 order by p.username`, [req.userId]));

  app.put('/blocks/:username', async (req) => {
    const { username: name } = z.object({ username }).parse(req.params);
    const { muted } = z.object({ muted: z.boolean().default(false) }).parse(req.body ?? {});
    const u = await q1('select id from profiles where username=$1', [name]);
    if (!u) throw notFound('Torcedor');
    if (u.id === req.userId) throw new HttpError(422, 'rule_violation', 'Você não pode bloquear a si mesmo.');
    await tx(async (c) => {
      await q(`insert into blocks (blocker_id, blocked_id, muted_only) values ($1,$2,$3)
               on conflict (blocker_id, blocked_id) do update set muted_only = excluded.muted_only`, [req.userId, u.id, muted], c);
      if (!muted) await q('delete from follows where (follower_id=$1 and followed_id=$2) or (follower_id=$2 and followed_id=$1)', [req.userId, u.id], c);
    });
    return { blocked: !muted, muted };
  });

  app.delete('/blocks/:username', async (req) => {
    const { username: name } = z.object({ username }).parse(req.params);
    await q('delete from blocks where blocker_id=$1 and blocked_id=(select id from profiles where username=$2)', [req.userId, name]);
    return { ok: true };
  });

  app.post('/reports', async (req, reply) => {
    const b = z.object({
      target_type: z.enum(['watch_log', 'comment', 'profile']),
      target_id: z.string().min(1).max(64), reason: z.string().trim().min(3).max(300),
    }).parse(req.body);
    await q('insert into reports (reporter_id, target_type, target_id, reason) values ($1,$2,$3,$4)',
      [req.userId, b.target_type, b.target_id, b.reason]);
    return reply.code(201).send({ ok: true });
  });
}

function page(rows: any[], limit: number) {
  const more = rows.length > limit;
  const items = rows.slice(0, limit);
  return { items, next_cursor: more ? makeCursor(items[items.length - 1]) : null };
}
