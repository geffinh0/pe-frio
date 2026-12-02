import pg from 'pg';
import { config } from './config.js';

// numeric/bigint chegam como número no JSON (ids de partida cabem em Number)
pg.types.setTypeParser(20, (v) => Number(v));
pg.types.setTypeParser(1700, (v) => Number(v));

export const pool = new pg.Pool({ connectionString: config.databaseUrl, max: 10 });

export type Db = Pick<pg.Pool, 'query'>;

export async function q<T extends pg.QueryResultRow = any>(text: string, params: unknown[] = [], db: Db = pool) {
  return (await db.query<T>(text, params as any[])).rows;
}
export async function q1<T extends pg.QueryResultRow = any>(text: string, params: unknown[] = [], db: Db = pool) {
  return (await q<T>(text, params, db))[0] as T | undefined;
}

export async function tx<T>(fn: (c: pg.PoolClient) => Promise<T>): Promise<T> {
  const c = await pool.connect();
  try {
    await c.query('begin');
    const r = await fn(c);
    await c.query('commit');
    return r;
  } catch (e) {
    await c.query('rollback').catch(() => {});
    throw e;
  } finally {
    c.release();
  }
}
