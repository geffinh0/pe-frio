import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';

const url = process.env.TEST_DATABASE_URL;
if (!url || !/_test$/.test(new URL(url).pathname.slice(1))) throw new Error('TEST_DATABASE_URL deve terminar em _test');
process.env.DATABASE_URL = url;
process.env.JWT_SECRET = 'x'.repeat(40);

const { pool, q, q1 } = await import('../src/db.js');
const { migrate } = await import('../src/migrate.js');
const { syncTick, defaultSyncConfig, callsToday } = await import('../src/football/scheduler.js');

after(() => pool.end());

const T0 = new Date('2026-12-06T19:00:00Z'); // apito inicial do jogo de teste
const at = (min: number) => new Date(T0.getTime() + min * 60000);

let clock = T0;
const calls = { calendar: 0, results: 0 };
let failWith: string | null = null;
const deps = {
  now: () => clock,
  calendar: async () => { calls.calendar++; if (failWith) throw new Error(failWith); return 380; },
  results: async () => { calls.results++; if (failWith) throw new Error(failWith); return 10; },
};
const tick = (min: number, cfg = defaultSyncConfig(['BSA'], 60)) => { clock = at(min); return syncTick(deps, cfg); };

before(async () => {
  await pool.query('drop schema public cascade; create schema public;');
  await migrate(undefined, () => {});
  await q(`insert into teams (external_id,name,short_name,slug) values ('1','A','AAA','a'),('2','B','BBB','b')`);
  await q(`insert into competitions (external_id,name,season,type) values ('BSA-2026','Série A',2026,'liga')`);
  await q(`insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status)
           select 'fd-1', c.id, 1, 2, $1, 'scheduled' from competitions c`, [T0]);
});

test('sem jogo pendente: 1 chamada de calendário por dia e mais nada', async () => {
  // o jogo ainda não passou de 100 min (tique em T0-30h), então só o calendário
  assert.equal((await tick(-30 * 60)).length, 1);
  assert.deepEqual(calls, { calendar: 1, results: 0 });
  assert.equal((await tick(-29 * 60)).length, 0, 'uma hora depois: nada');
  assert.equal((await tick(-10 * 60)).length, 0);
  assert.deepEqual(calls, { calendar: 1, results: 0 });
  assert.equal((await tick(-5 * 60)).length, 1, 'passadas 24 h: calendário de novo');
  assert.deepEqual(calls, { calendar: 2, results: 0 });
});

test('resultados: só depois do jogo provavelmente ter acabado, a cada 10 min, até terminar', async () => {
  const before = { ...calls };
  await tick(0); await tick(30); await tick(99);
  assert.deepEqual(calls, before, 'nada durante o jogo: não existe placar ao vivo');

  await tick(101);
  assert.equal(calls.results, before.results + 1, '100 min depois do apito: primeira consulta');
  await tick(105);
  assert.equal(calls.results, before.results + 1, 'dentro da janela de 10 min: nada');
  await tick(112);
  assert.equal(calls.results, before.results + 2, 'a cada 10 min enquanto pendente');

  // o resultado chegou: o jogo terminou no banco; acabam as consultas
  await q(`update matches set status='finished', home_score=1, away_score=0`);
  await tick(130); await tick(200); await tick(400);
  assert.equal(calls.results, before.results + 2, 'sem jogo pendente: zero chamadas');
});

test('jogo pendente há mais de 4 h entra no ritmo lento (20 min)', async () => {
  await q(`update matches set status='scheduled', home_score=null, away_score=null`);
  const n0 = calls.results;
  await tick(260); // 4h20 depois do apito
  const n1 = calls.results;
  await tick(270);
  assert.equal(calls.results, n1, '10 min depois: ainda dentro do ritmo lento');
  await tick(281);
  assert.equal(calls.results, n1 + 1, '20 min depois: consulta');
  assert.ok(n1 >= n0);
});

test('erro 429 pausa por 15 minutos', async () => {
  await q(`delete from sync_state where key like 'results:%'`);
  const n0 = calls.results;
  failWith = 'football-data.org: limite de chamadas (429)';
  const out = await tick(300);
  assert.match(out[0], /falhou/);
  failWith = null;
  await tick(310);
  assert.equal(calls.results, n0 + 1, 'pausado: nenhuma chamada nova em 10 min');
  await tick(316);
  assert.equal(calls.results, n0 + 2, 'passados 15 min volta a tentar');
});

test('teto diário de chamadas', async () => {
  await q('delete from api_calls');
  await q(`delete from sync_state`);
  const cfg = defaultSyncConfig(['BSA'], 2);
  const n0 = calls.calendar + calls.results;
  await tick(320, cfg); // calendário (1)
  await tick(345, cfg); // resultados (2): pendente há > 4 h => ritmo de 20 min
  const out = await tick(370, cfg); // estouraria o teto
  assert.equal(calls.calendar + calls.results, n0 + 2);
  assert.match(out[0], /orçamento diário/);
  assert.equal(await callsToday(clock), 2);
  const row = await q1('select calls from api_calls');
  assert.equal(row.calls, 2);
});
