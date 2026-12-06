import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { requireAuth } from '../auth.js';
import { HttpError, intId, notFound } from '../http.js';
import { q, q1 } from '../db.js';

const goals = z.number().int().min(0).max(20);

const body = z
  .object({
    pick: z.enum(['home', 'draw', 'away']).optional(),
    home_goals: goals.optional(),
    away_goals: goals.optional(),
  })
  .refine((b) => (b.home_goals === undefined) === (b.away_goals === undefined), 'Informe os dois lados do placar ou nenhum.')
  .refine((b) => b.pick !== undefined || b.home_goals !== undefined, 'Escolha o resultado ou cravar o placar.');

export async function predictionsRoutes(app: FastifyInstance) {
  app.addHook('preHandler', requireAuth);

  // Cria ou troca o palpite. A trava de horário (e o cálculo do resultado a partir do placar) ficam no banco.
  app.put('/matches/:id/prediction', async (req) => {
    const { id } = z.object({ id: intId }).parse(req.params);
    const b = body.parse(req.body);
    if (!(await q1('select 1 from matches where id=$1', [id]))) throw notFound('Jogo');
    const row = await q1(
      `insert into predictions (user_id, match_id, pick, home_goals, away_goals) values ($1,$2,$3,$4,$5)
       on conflict (user_id, match_id) do update
         set pick = excluded.pick, home_goals = excluded.home_goals, away_goals = excluded.away_goals
       returning pick, home_goals, away_goals, points`,
      [req.userId, id, b.pick ?? null, b.home_goals ?? null, b.away_goals ?? null]);
    return row;
  });

  app.delete('/matches/:id/prediction', async (req, reply) => {
    const { id } = z.object({ id: intId }).parse(req.params);
    const r = await q(
      `delete from predictions pr using matches m
       where pr.user_id = $1 and pr.match_id = $2 and m.id = pr.match_id and m.status = 'scheduled' and m.kickoff_at > now()
       returning pr.match_id`, [req.userId, id]);
    if (!r.length) {
      const exists = await q1('select 1 from predictions where user_id=$1 and match_id=$2', [req.userId, id]);
      if (exists) throw new HttpError(422, 'rule_violation', 'Palpites encerrados: o jogo já começou.');
      throw notFound('Palpite');
    }
    return reply.code(204).send();
  });
}
