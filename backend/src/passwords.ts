import { randomBytes, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';

const scryptAsync = promisify(scrypt) as (pw: string, salt: Buffer, len: number) => Promise<Buffer>;

export async function hashSecret(secret: string): Promise<string> {
  const salt = randomBytes(16);
  return `scrypt$${salt.toString('hex')}$${(await scryptAsync(secret, salt, 64)).toString('hex')}`;
}

export async function checkSecret(secret: string, stored: string): Promise<boolean> {
  const [alg, salt, hash] = stored.split('$');
  if (alg !== 'scrypt' || !salt || !hash) return false;
  const got = await scryptAsync(secret, Buffer.from(salt, 'hex'), 64);
  const want = Buffer.from(hash, 'hex');
  return got.length === want.length && timingSafeEqual(got, want);
}

// Hash falso para gastar o mesmo tempo quando a conta não existe (não revela quais e-mails têm conta).
export const DUMMY_HASH = await hashSecret('dummy-secret');

// ───────── Código de recuperação (substitui o e-mail de "esqueci a senha")
// 16 caracteres do alfabeto Crockford (sem I, L, O, U): 80 bits de entropia, no formato XXXX-XXXX-XXXX-XXXX.
const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

export function newRecoveryCode(): string {
  const bytes = randomBytes(16);
  const chars = Array.from(bytes, (b) => ALPHABET[b % 32]);
  return [0, 4, 8, 12].map((i) => chars.slice(i, i + 4).join('')).join('-');
}

/** Tolera minúsculas, espaços, hífens e as confusões O/0, I/L/1. */
export function normalizeRecoveryCode(input: string): string {
  return input.toUpperCase().replace(/[^A-Z0-9]/g, '').replace(/O/g, '0').replace(/[IL]/g, '1');
}

// ───────── Limite de tentativas por chave (e-mail), na memória: protege contra força bruta
export class AttemptLimiter {
  private map = new Map<string, { fails: number; first: number }>();
  constructor(private max: number, private windowMs: number) {}
  blocked(key: string): boolean {
    const e = this.map.get(key);
    if (!e) return false;
    if (Date.now() - e.first > this.windowMs) { this.map.delete(key); return false; }
    return e.fails >= this.max;
  }
  fail(key: string) {
    const e = this.map.get(key);
    if (!e || Date.now() - e.first > this.windowMs) this.map.set(key, { fails: 1, first: Date.now() });
    else e.fails++;
  }
  ok(key: string) { this.map.delete(key); }
}
