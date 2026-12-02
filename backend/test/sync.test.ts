import { test, after } from 'node:test';
import assert from 'node:assert/strict';

const url = process.env.TEST_DATABASE_URL;
if (!url || !/_test$/.test(new URL(url).pathname.slice(1))) throw new Error('TEST_DATABASE_URL deve terminar em _test');
process.env.DATABASE_URL = url;
process.env.JWT_SECRET = 'x'.repeat(40);
process.env.ADMIN_TOKEN = 'admin-secret-token';

const { pool, q, q1 } = await import('../src/db.js');
const { migrate } = await import('../src/migrate.js');
const { upsertPayload, regularScore, mapStatus, slugify } = await import('../src/football/footballData.js');
const { flushPushes, pushText } = await import('../src/push.js');
const { buildApp } = await import('../src/app.js');

after(() => pool.end());

const t = (id: number, name: string, tla: string) => ({ id, name, shortName: name, tla, crest: `https://c/${id}.png` });
const payload = {
  competition: { id: 2013, name: 'Campeonato Brasileiro Série A', code: 'BSA' }, filters: { season: '2026' },
  matches: [
    { id: 1, utcDate: '2026-04-10T22:00:00Z', status: 'FINISHED', matchday: 1, homeTeam: t(10, 'Corinthians', 'COR'), awayTeam: t(11, 'São Paulo', 'SAO'), score: { fullTime: { home: 2, away: 1 } } },
    { id: 2, utcDate: '2026-04-17T22:00:00Z', status: 'TIMED', matchday: 2, homeTeam: t(11, 'São Paulo', 'SAO'), awayTeam: t(10, 'Corinthians', 'COR'), score: { fullTime: { home: null, away: null } } },
  ],
};

test('mapeamento de status e placar', () => {
  assert.equal(mapStatus('IN_PLAY'), 'live'); assert.equal(mapStatus('TIMED'), 'scheduled'); assert.equal(mapStatus('CANCELLED'), 'postponed');
  assert.deepEqual(regularScore({ ...payload.matches[0], score: { fullTime: { home: 5, away: 4 }, penalties: { home: 4, away: 3 } } }), [1, 1]);
  assert.equal(slugify('São Paulo'), 'sao-paulo');
});

test('sincronização é idempotente e dispara apito final + push', async () => {
  await pool.query('drop schema public cascade; create schema public;');
  await migrate(undefined, () => {});
  // usuário que torce pelo Corinthians, criado antes de o jogo terminar
  await upsertPayload({ ...payload, matches: [{ ...payload.matches[0], status: 'TIMED', score: { fullTime: { home: null, away: null } } }] });
  const cor = await q1(`select id from teams where slug='corinthians'`);
  await q('insert into profiles (username, favorite_team_id) values ($1,$2)', ['fiel', cor.id]);

  assert.equal(await upsertPayload(payload), 2);
  assert.equal(await upsertPayload(payload), 2);
  assert.equal((await q1('select count(*)::int n from matches')).n, 2);
  assert.equal((await q1('select count(*)::int n from teams')).n, 2);
  const m = await q1(`select status, home_score, away_score, finished_at from matches where external_id='fd-1'`);
  assert.deepEqual([m.status, m.home_score, m.away_score], ['finished', 2, 1]);
  assert.ok(m.finished_at);

  const n = await q1(`select count(*)::int n from notifications where type='final_whistle'`);
  assert.equal(n.n, 1, 'apito final notificado uma vez, mesmo com sync repetido');
  assert.equal(await flushPushes(), 0, 'sem FCM configurado nada é enviado');
  assert.equal((await q1('select pushed_at from notifications')).pushed_at !== null, true, 'mas é marcado como processado');
  assert.equal(pushText({ type: 'final_whistle', home: 'COR', away: 'SAO', hs: 2, as: 1 }).body, 'COR 2 x 1 SAO. Você viu? Registre agora');
});

test('admin: escalação manual e proteção por token', async () => {
  const app = await buildApp({ logger: false });
  const mid = (await q1(`select id from matches where external_id='fd-1'`)).id;
  const body = { home: [{ name: 'Memphis Depay', position: 'ATA' }, { name: 'Técnico X', role: 'tecnico' }], away: [{ name: 'Lucas Moura', position: 'ATA' }] };
  const denied = await app.inject({ method: 'POST', url: `/v1/admin/matches/${mid}/lineup`, payload: body });
  assert.equal(denied.statusCode, 401);
  const ok = await app.inject({ method: 'POST', url: `/v1/admin/matches/${mid}/lineup`, payload: body, headers: { 'x-admin-token': 'admin-secret-token' } });
  assert.equal(ok.statusCode, 200); assert.equal(ok.json().lineup_size, 3);
  // reenviar substitui, não duplica
  await app.inject({ method: 'POST', url: `/v1/admin/matches/${mid}/lineup`, payload: body, headers: { 'x-admin-token': 'admin-secret-token' } });
  assert.equal((await q1('select count(*)::int n from lineups')).n, 3);
  await app.close();
});
