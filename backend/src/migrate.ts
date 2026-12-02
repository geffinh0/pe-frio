import { readdir, readFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pool } from './db.js';
import { config } from './config.js';

export async function migrate(dir = config.migrationsDir, log = console.log) {
  const c = await pool.connect();
  try {
    await c.query('select pg_advisory_lock(727001)');
    await c.query('create table if not exists schema_migrations (name text primary key, applied_at timestamptz not null default now())');
    const done = new Set((await c.query('select name from schema_migrations')).rows.map((r) => r.name));
    const files = (await readdir(resolve(dir))).filter((f) => f.endsWith('.sql')).sort();
    for (const f of files) {
      if (done.has(f)) continue;
      log(`migrate: aplicando ${f}`);
      try {
        await c.query('begin');
        await c.query(await readFile(join(resolve(dir), f), 'utf8'));
        await c.query('insert into schema_migrations (name) values ($1)', [f]);
        await c.query('commit');
      } catch (e) {
        await c.query('rollback');
        throw new Error(`falha em ${f}: ${(e as Error).message}`);
      }
    }
    log('migrate: banco em dia');
  } finally {
    await c.query('select pg_advisory_unlock(727001)').catch(() => {});
    c.release();
  }
}

if (import.meta.url === `file://${process.argv[1]}`) {
  migrate().then(() => pool.end()).catch((e) => { console.error(e); process.exit(1); });
}
