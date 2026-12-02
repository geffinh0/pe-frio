import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { requireAuth } from '../auth.js';
import { forbidden, HttpError, notFound, uuid } from '../http.js';
import { maskProfanity } from '../profanity.js';
import { q, q1 } from '../db.js';
import { LOG_COLS, LOG_FROM, notBlocked, visible } from '../sql.js';

const where = z.enum(['stadium', 'tv', 'streaming', 'bar', 'radio']);
const how = z.enum(['full', 'half', 'highlights']);
const rating = z.number().min(0.5).max(5).refine((v) => Number.isInteger(v * 2), 'use passos de 0,5');
const review = z.string().trim().max(500).nullable();

const createBody = z.object({
  match_id: z.number().int().positive(),
  watched_where: where, watched_how: how.default('full'),
  rating: rating.nullish(), review: review.optional(),
});
const updateBody = z.object({
  watched_where: where.optional(), watched_how: how.optional(),
  rating: rating.nullable().optional(), review: review.optional(),
});

async function loadLog(id: string, viewer: string) {
  const row = await q1(
    `select ${LOG_COLS} from ${LOG_FROM}
     where wl.id = $2 and wl.is_hidden = false and ${notBlocked('wl.user_id')}`, [viewer, id]);
  if (!row) throw notFound('Registro');
  return row;
}

export async function logsRoutes(app: FastifyInstance) {
  app.addHook('preHandler', requireAuth);

  app.post('/logs', async (req, reply) => {
    const b = createBody.parse(req.body);
    const existing = await q1('select id from watch_logs where user_id=$1 and match_id=$2', [req.userId, b.match_id]);
    if (existing) throw new HttpError(409, 'conflict', 'Você já registrou esse jogo.');
    const created = await q1(
      `insert into watch_logs (user_id, match_id, watched_where, watched_how, rating, review)
       values ($1,$2,$3,$4,$5,$6) returning id`,
      [req.userId, b.match_id, b.watched_where, b.watched_how, b.rating ?? null,
       b.review ? maskProfanity(b.review) : null]);
    return reply.code(201).send(await loadLog(created.id, req.userId));
  });

  app.get('/logs/:id', async (req) => loadLog(z.object({ id: uuid }).parse(req.params).id, req.userId));

  app.patch('/logs/:id', async (req) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    const b = updateBody.parse(req.body);
    const own = await q1('select user_id from watch_logs where id=$1', [id]);
    if (!own) throw notFound('Registro');
    if (own.user_id !== req.userId) throw forbidden();
    await q(
      `update watch_logs set
         watched_where = coalesce($2, watched_where), watched_how = coalesce($3, watched_how),
         rating = case when $4::boolean then $5 else rating end,
         review = case when $6::boolean then $7 else review end
       where id = $1`,
      [id, b.watched_where ?? null, b.watched_how ?? null,
       b.rating !== undefined, b.rating ?? null,
       b.review !== undefined, b.review ? maskProfanity(b.review) : null]);
    return loadLog(id, req.userId);
  });

  app.delete('/logs/:id', async (req, reply) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    const r = await q('delete from watch_logs where id=$1 and user_id=$2 returning id', [id, req.userId]);
    if (!r.length) throw notFound('Registro');
    return reply.code(204).send();
  });

  // ───────── Curtidas
  app.put('/logs/:id/like', async (req) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    await loadLog(id, req.userId); // respeita bloqueio e registro oculto
    await q('insert into likes (user_id, watch_log_id) values ($1,$2) on conflict do nothing', [req.userId, id]);
    return q1('select likes_count from watch_logs where id=$1', [id]);
  });
  app.delete('/logs/:id/like', async (req) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    await q('delete from likes where user_id=$1 and watch_log_id=$2', [req.userId, id]);
    return q1('select likes_count from watch_logs where id=$1', [id]);
  });

  // ───────── Comentários (respostas em um nível)
  app.get('/logs/:id/comments', async (req) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    await loadLog(id, req.userId);
    const rows = await q(
      `select c.id, c.parent_id, c.body, c.created_at,
              json_build_object('id',u.id,'username',u.username,'display_name',u.display_name,'avatar_url',u.avatar_url) as author
       from comments c join profiles u on u.id = c.user_id
       where c.watch_log_id = $2 and c.is_hidden = false and ${visible('c.user_id')}
       order by c.created_at`, [req.userId, id]);
    // agrupa respostas sob o comentário pai
    const top = rows.filter((r: any) => !r.parent_id).map((r: any) => ({ ...r, replies: [] as any[] }));
    const byId = new Map(top.map((t: any) => [t.id, t]));
    for (const r of rows.filter((r: any) => r.parent_id)) byId.get(r.parent_id)?.replies.push(r);
    return top;
  });

  app.post('/logs/:id/comments', async (req, reply) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    const b = z.object({ body: z.string().trim().min(1).max(300), parent_id: uuid.optional() }).parse(req.body);
    await loadLog(id, req.userId);
    const c = await q1(
      `insert into comments (watch_log_id, user_id, parent_id, body) values ($1,$2,$3,$4) returning id, parent_id, body, created_at`,
      [id, req.userId, b.parent_id ?? null, maskProfanity(b.body)]);
    return reply.code(201).send(c);
  });

  app.delete('/comments/:id', async (req, reply) => {
    const { id } = z.object({ id: uuid }).parse(req.params);
    // autor do comentário ou dono do registro podem apagar
    const r = await q(
      `delete from comments c using watch_logs wl
       where c.id = $1 and wl.id = c.watch_log_id and (c.user_id = $2 or wl.user_id = $2) returning c.id`, [id, req.userId]);
    if (!r.length) throw notFound('Comentário');
    return reply.code(204).send();
  });
}
