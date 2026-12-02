import type { FastifyInstance } from 'fastify';
import { randomBytes, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { z } from 'zod';
import { signToken, type Verifiers } from '../auth.js';
import { config } from '../config.js';
import { HttpError } from '../http.js';
import { q1, tx } from '../db.js';

type Provider = 'email' | 'google' | 'apple' | 'dev';

const scryptAsync = promisify(scrypt) as (pw: string, salt: Buffer, len: number) => Promise<Buffer>;

async function hashPassword(pw: string): Promise<string> {
  const salt = randomBytes(16);
  return `scrypt$${salt.toString('hex')}$${(await scryptAsync(pw, salt, 64)).toString('hex')}`;
}

async function checkPassword(pw: string, stored: string): Promise<boolean> {
  const [alg, salt, hash] = stored.split('$');
  if (alg !== 'scrypt' || !salt || !hash) return false;
  const got = await scryptAsync(pw, Buffer.from(salt, 'hex'), 64);
  const want = Buffer.from(hash, 'hex');
  return got.length === want.length && timingSafeEqual(got, want);
}

// Hash falso para gastar o mesmo tempo quando o e-mail não existe (não revela quais e-mails têm conta).
const DUMMY = await hashPassword('dummy-password');

const credentials = z.object({
  email: z.string().trim().toLowerCase().email('E-mail inválido.').max(120),
  password: z.string().min(8, 'A senha precisa ter pelo menos 8 caracteres.').max(128),
});

const body = z.object({ idToken: z.string().min(10) });

async function loginWith(provider: Provider, subject: string, email?: string, passwordHash?: string) {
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
    await q1(
      'insert into auth_identities (provider, subject, user_id, email, password_hash) values ($1,$2,$3,$4,$5)',
      [provider, subject, p.id, email ?? null, passwordHash ?? null], c);
    return { token: await signToken(p.id), user: p, isNew: true };
  });
}

export async function authRoutes(app: FastifyInstance, opts: { verifiers: Verifiers }) {
  const limit = { config: { rateLimit: { max: 20, timeWindow: '1 minute' } } };

  app.post('/auth/register', limit, async (req) => {
    const { email, password } = credentials.parse(req.body);
    if (await q1("select 1 from auth_identities where provider='email' and subject=$1", [email])) {
      throw new HttpError(409, 'email_taken', 'Esse e-mail já tem conta. Entre com a sua senha.');
    }
    return loginWith('email', email, email, await hashPassword(password));
  });

  app.post('/auth/login', limit, async (req) => {
    const { email, password } = credentials.parse(req.body);
    const row = await q1<{ user_id: string; password_hash: string }>(
      "select user_id, password_hash from auth_identities where provider='email' and subject=$1", [email]);
    const ok = await checkPassword(password, row?.password_hash ?? DUMMY);
    if (!row || !ok) throw new HttpError(401, 'invalid_credentials', 'E-mail ou senha incorretos.');
    const user = await q1('select * from profiles where id=$1', [row.user_id]);
    return { token: await signToken(row.user_id), user, isNew: false };
  });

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
