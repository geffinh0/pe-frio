import { createRemoteJWKSet, jwtVerify, SignJWT } from 'jose';
import type { FastifyReply, FastifyRequest } from 'fastify';
import { config } from './config.js';

const key = () => new TextEncoder().encode(config.jwtSecret);

export async function signToken(userId: string): Promise<string> {
  return new SignJWT({}).setProtectedHeader({ alg: 'HS256' }).setSubject(userId).setIssuedAt()
    .setExpirationTime(`${config.jwtTtlDays}d`).sign(key());
}

export async function verifyToken(token: string): Promise<string | null> {
  try {
    const { payload } = await jwtVerify(token, key(), { algorithms: ['HS256'] });
    return payload.sub ?? null;
  } catch { return null; }
}

declare module 'fastify' {
  interface FastifyRequest { userId: string }
}

export async function requireAuth(req: FastifyRequest, reply: FastifyReply) {
  const h = req.headers.authorization ?? '';
  const id = h.startsWith('Bearer ') ? await verifyToken(h.slice(7)) : null;
  if (!id) return reply.code(401).send({ error: 'unauthorized', message: 'Faça login para continuar.' });
  req.userId = id;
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
