import type { FastifyInstance } from 'fastify';
import { randomBytes } from 'node:crypto';
import { z } from 'zod';
import { invalidateAccountCache, signToken, type Verifiers } from '../auth.js';
import { config } from '../config.js';
import { HttpError } from '../http.js';
import { q, q1, tx } from '../db.js';
import { AttemptLimiter, checkSecret, DUMMY_HASH, hashSecret, newRecoveryCode, normalizeRecoveryCode } from '../passwords.js';

type Provider = 'email' | 'google' | 'apple' | 'dev';

const email = z.string().trim().toLowerCase().email('E-mail inválido.').max(120);
const password = z.string().min(8, 'A senha precisa ter pelo menos 8 caracteres.').max(128);
const credentials = z.object({ email, password });
const body = z.object({ idToken: z.string().min(10) });

// Sem SMTP não há "link por e-mail"; a defesa contra força bruta é por e-mail, além do limite por IP.
const loginFails = new AttemptLimiter(10, 15 * 60_000);
const recoverFails = new AttemptLimiter(5, 15 * 60_000);
const tooMany = () => new HttpError(429, 'too_many_attempts', 'Muitas tentativas. Aguarde alguns minutos e tente de novo.');

async function loginWith(provider: Provider, subject: string, mail?: string, secrets?: { passwordHash: string; recoveryHash: string }) {
  return tx(async (c) => {
    const existing = await q1<{ user_id: string }>('select user_id from auth_identities where provider=$1 and subject=$2', [provider, subject], c);
    if (existing) {
      const p = await q1('select * from profiles where id=$1', [existing.user_id], c);
      if (p.banned_at) throw new HttpError(403, 'banned', 'Sua conta foi suspensa.');
      return { token: await signToken(existing.user_id), user: p, isNew: false };
    }
    // @usuário provisório; o onboarding troca por um de verdade
    const p = await q1(
      `insert into profiles (username, display_name) values ($1, $2) returning *`,
      ['u' + randomBytes(5).toString('hex'), mail?.split('@')[0] ?? null], c);
    await q1(
      'insert into auth_identities (provider, subject, user_id, email, password_hash, recovery_hash) values ($1,$2,$3,$4,$5,$6)',
      [provider, subject, p.id, mail ?? null, secrets?.passwordHash ?? null, secrets?.recoveryHash ?? null], c);
    return { token: await signToken(p.id), user: p, isNew: true };
  });
}

export async function authRoutes(app: FastifyInstance, opts: { verifiers: Verifiers }) {
  const limit = { config: { rateLimit: { max: config.authRateLimitPerMin, timeWindow: '1 minute' } } };

  // Cria a conta e devolve o código de recuperação UMA vez. É ele que permite redefinir a senha sem e-mail.
  app.post('/auth/register', limit, async (req) => {
    const c = credentials.parse(req.body);
    if (await q1("select 1 from auth_identities where provider='email' and subject=$1", [c.email])) {
      throw new HttpError(409, 'email_taken', 'Esse e-mail já tem conta. Entre com a sua senha.');
    }
    const recovery = newRecoveryCode();
    const res = await loginWith('email', c.email, c.email, {
      passwordHash: await hashSecret(c.password), recoveryHash: await hashSecret(normalizeRecoveryCode(recovery)),
    });
    return { ...res, recovery_code: recovery };
  });

  app.post('/auth/login', limit, async (req) => {
    const c = credentials.parse(req.body);
    if (loginFails.blocked(c.email)) throw tooMany();
    const row = await q1<{ user_id: string; password_hash: string }>(
      "select user_id, password_hash from auth_identities where provider='email' and subject=$1", [c.email]);
    const ok = await checkSecret(c.password, row?.password_hash ?? DUMMY_HASH);
    if (!row || !ok) {
      loginFails.fail(c.email);
      throw new HttpError(401, 'invalid_credentials', 'E-mail ou senha incorretos.');
    }
    loginFails.ok(c.email);
    const user = await q1('select * from profiles where id=$1', [row.user_id]);
    if (user.banned_at) throw new HttpError(403, 'banned', 'Sua conta foi suspensa.');
    return { token: await signToken(row.user_id), user, isNew: false };
  });

  // "Esqueci a senha" sem e-mail: e-mail + código de recuperação + nova senha.
  // O código é de uso único: ao redefinir, geramos outro (mostrado uma vez) e derrubamos as sessões antigas.
  app.post('/auth/recover', { config: { rateLimit: { max: Math.ceil(config.authRateLimitPerMin / 2), timeWindow: '1 minute' } } }, async (req) => {
    const b = z.object({ email, recovery_code: z.string().min(8).max(40), new_password: password }).parse(req.body);
    if (recoverFails.blocked(b.email)) throw tooMany();
    const row = await q1<{ user_id: string; recovery_hash: string | null }>(
      "select user_id, recovery_hash from auth_identities where provider='email' and subject=$1", [b.email]);
    const ok = await checkSecret(normalizeRecoveryCode(b.recovery_code), row?.recovery_hash ?? DUMMY_HASH);
    if (!row || !row.recovery_hash || !ok) {
      recoverFails.fail(b.email);
      throw new HttpError(401, 'invalid_recovery', 'E-mail ou código de recuperação incorretos.');
    }
    recoverFails.ok(b.email);
    const profile = await q1('select banned_at from profiles where id=$1', [row.user_id]);
    if (profile.banned_at) throw new HttpError(403, 'banned', 'Sua conta foi suspensa.');
    const next = newRecoveryCode();
    await q("update auth_identities set password_hash=$2, recovery_hash=$3 where provider='email' and subject=$1",
      [b.email, await hashSecret(b.new_password), await hashSecret(normalizeRecoveryCode(next))]);
    await q('update profiles set tokens_valid_after = $2 where id=$1', [row.user_id, new Date()]); // relógio do Node, o mesmo que carimba os tokens
    invalidateAccountCache(row.user_id);
    loginFails.ok(b.email);
    const user = await q1('select * from profiles where id=$1', [row.user_id]);
    return { token: await signToken(row.user_id), user, isNew: false, recovery_code: next };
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
