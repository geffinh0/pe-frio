// Painel mínimo (sem tela): escalações cadastradas à mão e moderação. Protegido por ADMIN_TOKEN.
import type { FastifyInstance } from 'fastify';
import { timingSafeEqual } from 'node:crypto';
import { z } from 'zod';
import { HttpError, intId, notFound, uuid } from '../http.js';
import { q, q1, tx } from '../db.js';
import { slugify } from '../football/footballData.js';
import { invalidateAccountCache } from '../auth.js';
import { hashSecret, newRecoveryCode, normalizeRecoveryCode } from '../passwords.js';

const player = z.object({
  name: z.string().min(2).max(80), position: z.string().max(10).optional(),
  role: z.enum(['titular', 'reserva', 'tecnico']).default('titular'), minutes: z.number().int().min(0).max(130).optional(),
});

export async function adminRoutes(app: FastifyInstance) {
  const token = process.env.ADMIN_TOKEN ?? '';
  app.addHook('preHandler', async (req) => {
    const got = Buffer.from(String(req.headers['x-admin-token'] ?? ''));
    const want = Buffer.from(token);
    if (!token || got.length !== want.length || !timingSafeEqual(got, want)) throw new HttpError(401, 'unauthorized', 'Token de admin inválido.');
  });

  // POST /admin/matches/:id/lineup  { home: [...], away: [...] }  (substitui a escalação do jogo)
  app.post('/admin/matches/:id/lineup', async (req) => {
    const { id } = z.object({ id: intId }).parse(req.params);
    const b = z.object({ home: z.array(player).max(40), away: z.array(player).max(40) }).parse(req.body);
    const m = await q1('select home_team_id, away_team_id from matches where id=$1', [id]);
    if (!m) throw notFound('Jogo');
    return tx(async (c) => {
      await q('delete from lineups where match_id=$1', [id], c);
      let n = 0;
      for (const [side, teamId] of [['home', m.home_team_id], ['away', m.away_team_id]] as const) {
        for (const p of b[side]) {
          const pl = await q1(
            `insert into players (external_id, name, position, team_id) values ($1,$2,$3,$4)
             on conflict (external_id) do update set position = coalesce(excluded.position, players.position), team_id = excluded.team_id
             returning id`, [`manual:${teamId}:${slugify(p.name)}`, p.name, p.position ?? null, teamId], c);
          await q('insert into lineups (match_id, player_id, team_id, role, minutes) values ($1,$2,$3,$4,$5) on conflict do nothing',
            [id, pl.id, teamId, p.role, p.minutes ?? null], c);
          n++;
        }
      }
      return { lineup_size: n };
    });
  });

  // Moderação: ocultar/mostrar resenha ou comentário denunciado e fechar a denúncia
  app.get('/admin/reports', async () => q(`select * from reports where status='open' order by created_at limit 100`));
  app.post('/admin/hide', async (req) => {
    const b = z.object({ target_type: z.enum(['watch_log', 'comment']), target_id: uuid, hidden: z.boolean().default(true) }).parse(req.body);
    const table = b.target_type === 'watch_log' ? 'watch_logs' : 'comments';
    await q(`update ${table} set is_hidden = $2 where id = $1`, [b.target_id, b.hidden]);
    await q(`update reports set status = 'reviewed' where target_type = $1 and target_id = $2 and status = 'open'`, [b.target_type, b.target_id]);
    return { ok: true };
  });

  // ───────── Usuários (sem painel, sem e-mail: tudo por aqui)
  app.get('/admin/users', async (req) => {
    const f = z.object({ q: z.string().max(60).optional(), limit: z.coerce.number().int().min(1).max(100).default(30), offset: z.coerce.number().int().min(0).default(0) }).parse(req.query);
    const like = f.q ? `%${f.q.toLowerCase().replace(/[\\%_]/g, (c) => '\\' + c)}%` : null;
    return q(
      `select p.id, p.username, p.display_name, ai.provider, ai.email, p.created_at, p.logs_count, p.followers_count,
              p.banned_at, p.banned_reason
       from profiles p
       left join lateral (select provider, email from auth_identities where user_id = p.id order by created_at limit 1) ai on true
       where $1::text is null or lower(p.username) like $1 or lower(coalesce(p.display_name, '')) like $1 or lower(coalesce(ai.email, '')) like $1
       order by p.created_at desc limit $2 offset $3`, [like, f.limit, f.offset]);
  });

  app.get('/admin/stats', async () => q1(
    `select (select count(*)::int from profiles) as users,
            (select count(*)::int from profiles where created_at > now() - interval '7 days') as new_7d,
            (select count(*)::int from profiles where banned_at is not null) as banned,
            (select count(*)::int from watch_logs) as logs,
            (select count(*)::int from predictions) as predictions,
            (select count(*)::int from reports where status = 'open') as open_reports`));

  // Suspende/reativa. Suspensos perdem o acesso na hora (as sessões são derrubadas).
  app.post('/admin/users/:id/ban', async (req) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    const b = z.object({ banned: z.boolean().default(true), reason: z.string().max(200).optional() }).parse(req.body ?? {});
    const r = await q(
      `update profiles set banned_at = case when $2 then now() else null end, banned_reason = case when $2 then $3 else null end,
                           tokens_valid_after = case when $2 then $4::timestamptz else tokens_valid_after end
       where id = $1 returning id`, [id, b.banned, b.reason ?? null, new Date()]);
    if (!r.length) throw notFound('Usuário');
    invalidateAccountCache(id);
    return { ok: true, banned: b.banned };
  });

  // "Esqueci a senha" sem e-mail: gera um código de recuperação novo para você passar ao usuário (suporte).
  // Com ele a pessoa redefine a senha em POST /v1/auth/recover. Derruba as sessões atuais.
  app.post('/admin/users/:id/recovery-code', async (req) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    const row = await q1("select 1 from auth_identities where user_id=$1 and provider='email'", [id]);
    if (!row) throw new HttpError(422, 'rule_violation', 'Essa conta usa Google/Apple e não tem senha para recuperar.');
    const code = newRecoveryCode();
    await q("update auth_identities set recovery_hash=$2 where user_id=$1 and provider='email'", [id, await hashSecret(normalizeRecoveryCode(code))]);
    await q('update profiles set tokens_valid_after = $2 where id=$1', [id, new Date()]);
    invalidateAccountCache(id);
    return { recovery_code: code };
  });

  app.delete('/admin/users/:id', async (req, reply) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    const r = await q('delete from profiles where id=$1 returning id', [id]);
    if (!r.length) throw notFound('Usuário');
    invalidateAccountCache(id);
    return reply.code(204).send();
  });

  // Consumo da API de futebol (últimos 14 dias) e estado do agendador
  app.get('/admin/api-usage', async () => ({
    days: await q(`select day, provider, calls, last_call_at from api_calls where day > current_date - 14 order by day desc, provider`),
    state: await q('select key, value, updated_at from sync_state order by key'),
  }));
}
