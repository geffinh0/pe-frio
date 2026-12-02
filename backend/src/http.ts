import type { FastifyInstance } from 'fastify';
import { z, ZodError } from 'zod';

export class HttpError extends Error {
  constructor(public status: number, public code: string, message: string) { super(message); }
}
export const notFound = (what = 'Recurso') => new HttpError(404, 'not_found', `${what} não encontrado.`);
export const forbidden = (msg = 'Você não pode fazer isso.') => new HttpError(403, 'forbidden', msg);

export function installErrorHandler(app: FastifyInstance) {
  app.setErrorHandler((err: any, req, reply) => {
    if (err instanceof HttpError) return reply.code(err.status).send({ error: err.code, message: err.message });
    if (err instanceof ZodError) {
      return reply.code(400).send({ error: 'invalid_request', message: 'Dados inválidos.', issues: err.issues.map((i) => ({ path: i.path.join('.'), message: i.message })) });
    }
    // erros do Postgres: P0001 = RAISE EXCEPTION dos triggers (regras de negócio)
    if (err?.code === 'P0001') return reply.code(422).send({ error: 'rule_violation', message: err.message });
    if (err?.code === '23505') return reply.code(409).send({ error: 'conflict', message: 'Já existe.' });
    if (err?.code === '23503') return reply.code(422).send({ error: 'invalid_reference', message: 'Referência inválida.' });
    if (err?.code === '23514') return reply.code(422).send({ error: 'invalid_value', message: 'Valor fora do permitido.' });
    if (err?.statusCode && err.statusCode < 500) return reply.code(err.statusCode).send({ error: err.code ?? 'bad_request', message: err.message });
    req.log.error(err);
    return reply.code(500).send({ error: 'internal', message: 'Erro interno.' });
  });
}

export const username = z.string().regex(/^[a-z0-9_]{3,20}$/, 'use 3 a 20 letras minúsculas, números ou _');
export const uuid = z.string().uuid();
export const intId = z.coerce.number().int().positive();
export const cursorSchema = z.string().max(100).optional();
export const limitSchema = z.coerce.number().int().min(1).max(50).default(20);
