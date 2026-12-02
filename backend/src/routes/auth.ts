import type { FastifyInstance } from 'fastify';
import { randomBytes } from 'node:crypto';
import { z } from 'zod';
import { signToken, type Verifiers } from '../auth.js';
import { config } from '../config.js';
import { HttpError } from '../http.js';
import { q1, tx } from '../db.js';

const body = z.object({ idToken: z.string().min(10) });

async function loginWith(provider: 'google' | 'apple' | 'dev', subject: string, email?: string) {
  return tx(async (c) => {
    const existing = await q1<{ user_id: string }>('select user_id from auth_identities where provider=$1 and subject=$2', [provider, subject], c);
    if (existing) {
      const p = await q1('select * from profiles where id=$1', [existing.user_id], c);
      return { token: await signToken(existing.user_id), user: p, isNew: false };
    }
    // @usuário provisório; o onboarding troca por um de verdade
    const p = await q1(
      `insert into profiles (username, display_name) values ($1, $2) returning *`,
      ['u' + randomBytes(5).toString('hex'), email?.split('@')[0] ?? null], c);
    await q1('insert into auth_identities (provider, subject, user_id, email) values ($1,$2,$3,$4)', [provider, subject, p.id, email ?? null], c);
    return { token: await signToken(p.id), user: p, isNew: true };
  });
}

export async function authRoutes(app: FastifyInstance, opts: { verifiers: Verifiers }) {
  const limit = { config: { rateLimit: { max: 20, timeWindow: '1 minute' } } };

  app.post('/auth/google', limit, async (req) => {
    const { idToken } = body.parse(req.body);
    const id = await opts.verifiers.google(idToken).catch(() => { throw new HttpError(401, 'invalid_token', 'Login com Google inválido.'); });
    return loginWith('google', id.subject, id.email);
  });

  app.post('/auth/apple', limit, async (req) => {
    const { idToken } = body.parse(req.body);
    const id = await opts.verifiers.apple(idToken).catch(() => { throw new HttpError(401, 'invalid_token', 'Login com Apple inválido.'); });
    return loginWith('apple', id.subject, id.email);
  });

  // Só para desenvolvimento/teste (ALLOW_DEV_LOGIN=true). Nunca ligar em produção.
  if (config.allowDevLogin) {
    app.post('/auth/dev', limit, async (req) => {
      const { name } = z.object({ name: z.string().min(1).max(40) }).parse(req.body);
      return loginWith('dev', name, `${name}@dev.local`);
    });
  }
}
