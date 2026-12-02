// Painel mínimo (sem tela): escalações cadastradas à mão e moderação. Protegido por ADMIN_TOKEN.
import type { FastifyInstance } from 'fastify';
import { timingSafeEqual } from 'node:crypto';
import { z } from 'zod';
import { HttpError, intId, notFound, uuid } from '../http.js';
import { q, q1, tx } from '../db.js';
import { slugify } from '../football/footballData.js';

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
}
