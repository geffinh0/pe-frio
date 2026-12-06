import { createRemoteJWKSet, jwtVerify, SignJWT } from 'jose';
import type { FastifyReply, FastifyRequest } from 'fastify';
import { config } from './config.js';
import { q1 } from './db.js';

const key = () => new TextEncoder().encode(config.jwtSecret);

export async function signToken(userId: string): Promise<string> {
  // t = instante de emissão em ms (o campo iat do JWT só tem segundos e não separa 'antes' de 'depois' no mesmo segundo)
  return new SignJWT({ t: Date.now() }).setProtectedHeader({ alg: 'HS256' }).setSubject(userId).setIssuedAt()
    .setExpirationTime(`${config.jwtTtlDays}d`).sign(key());
}

export async function verifyToken(token: string): Promise<{ sub: string; t: number } | null> {
  try {
    const { payload } = await jwtVerify(token, key(), { algorithms: ['HS256'] });
    return payload.sub ? { sub: payload.sub, t: typeof payload.t === 'number' ? payload.t : (payload.iat ?? 0) * 1000 } : null;
  } catch { return null; }
}

// ───────── Estado da conta (suspensa? sessões encerradas? apagada?) com cache curto para não pesar no banco
interface AccountState { exists: boolean; banned: boolean; validAfter: number; at: number }
const cache = new Map<string, AccountState>();
const TTL_MS = 30_000;

export function invalidateAccountCache(id?: string) { id ? cache.delete(id) : cache.clear(); }

async function accountState(id: string): Promise<AccountState> {
  const hit = cache.get(id);
  if (hit && Date.now() - hit.at < TTL_MS) return hit;
  const r = await q1<{ banned_at: Date | null; tokens_valid_after: Date | null }>(
    'select banned_at, tokens_valid_after from profiles where id=$1', [id]);
  const s: AccountState = {
    exists: !!r, banned: !!r?.banned_at,
    validAfter: r?.tokens_valid_after ? new Date(r.tokens_valid_after).getTime() : 0,
    at: Date.now(),
  };
  cache.set(id, s);
  return s;
}

declare module 'fastify' {
  interface FastifyRequest { userId: string }
}

export async function requireAuth(req: FastifyRequest, reply: FastifyReply) {
  const h = req.headers.authorization ?? '';
  const t = h.startsWith('Bearer ') ? await verifyToken(h.slice(7)) : null;
  if (!t) return reply.code(401).send({ error: 'unauthorized', message: 'Faça login para continuar.' });
  const s = await accountState(t.sub);
  if (!s.exists) return reply.code(401).send({ error: 'unauthorized', message: 'Sessão encerrada. Entre novamente.' });
  if (s.banned) return reply.code(403).send({ error: 'banned', message: 'Sua conta foi suspensa.' });
  if (t.t < s.validAfter) return reply.code(401).send({ error: 'unauthorized', message: 'Sessão encerrada. Entre novamente.' });
  req.userId = t.sub;
}

// ───────── Verificação do id_token dos provedores (injetável nos testes)
export interface Identity { subject: string; email?: string }
export interface Verifiers {
  google(idToken: string): Promise<Identity>;
  apple(idToken: string): Promise<Identity>;
}

const googleJwks = createRemoteJWKSet(new URL('https://www.googleapis.com/oauth2/v3/certs'));
const appleJwks = createRemoteJWKSet(new URL('https://appleid.apple.com/auth/keys'));

export const realVerifiers: Verifiers = {
  async google(idToken) {
    if (!config.googleClientIds.length) throw new Error('GOOGLE_CLIENT_IDS não configurado');
    const { payload } = await jwtVerify(idToken, googleJwks, {
      issuer: ['https://accounts.google.com', 'accounts.google.com'],
      audience: config.googleClientIds,
    });
    return { subject: String(payload.sub), email: payload.email as string | undefined };
  },
  async apple(idToken) {
    if (!config.appleClientId) throw new Error('APPLE_CLIENT_ID não configurado');
    const { payload } = await jwtVerify(idToken, appleJwks, {
      issuer: 'https://appleid.apple.com',
      audience: config.appleClientId,
    });
    return { subject: String(payload.sub), email: payload.email as string | undefined };
  },
};
