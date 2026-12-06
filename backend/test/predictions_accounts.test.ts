import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';

process.env.JWT_SECRET = 'x'.repeat(40);
process.env.ALLOW_DEV_LOGIN = 'true';
process.env.AUTH_RATE_LIMIT_PER_MIN = '1000'; // a trava por e-mail é o que está sendo testado, não o limite por IP
process.env.ADMIN_TOKEN = 'admin-secret-token-123';
process.env.UPLOAD_DIR = '/tmp/pefrio-test-uploads';
const url = process.env.TEST_DATABASE_URL;
if (!url || !/_test$/.test(new URL(url).pathname.slice(1))) throw new Error('TEST_DATABASE_URL deve terminar em _test');
process.env.DATABASE_URL = url;

const { pool, q, q1 } = await import('../src/db.js');
const { migrate } = await import('../src/migrate.js');
const { buildApp } = await import('../src/app.js');

let app: Awaited<ReturnType<typeof buildApp>>;
const ids: Record<string, number> = {};
const ADMIN = { 'x-admin-token': 'admin-secret-token-123' };

async function call(method: string, path: string, token?: string, body?: unknown, headers: Record<string, string> = {}) {
  const res = await app.inject({
    method: method as any, url: '/v1' + path, payload: body as any,
    headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers },
  });
  let json: any = null;
  try { json = res.body ? JSON.parse(res.body) : null; } catch { json = res.body; }
  return { status: res.statusCode, body: json };
}
async function dev(name: string) {
  const r = await call('POST', '/auth/dev', undefined, { name });
  return r.body as { token: string; user: any };
}

before(async () => {
  await pool.query('drop schema public cascade; create schema public;');
  await migrate(undefined, () => {});
  const team = async (n: string, s: string) => (await q1('insert into teams (external_id,name,short_name,slug) values ($1,$2,$3,$4) returning id', [s, n, s.toUpperCase(), s])).id;
  ids.cor = await team('Corinthians', 'cor'); ids.pal = await team('Palmeiras', 'pal');
  ids.comp = (await q1(`insert into competitions (external_id,name,season,type) values ('BSA-2026','Série A',2026,'liga') returning id`)).id;
  app = await buildApp({ logger: false });
});
after(async () => { await app.close(); await pool.end(); });

// ───────────────────────── palpites
test('palpite: fazer, trocar, apagar, travar no apito e pontuar', async () => {
  const ana = await dev('ana'); const bia = await dev('bia');
  await call('PATCH', '/me', ana.token, { username: 'ana', favorite_team_id: ids.cor });
  await call('PATCH', '/me', bia.token, { username: 'bia', favorite_team_id: ids.cor });
  await call('PUT', '/users/ana/follow', bia.token);

  const mid = (await q1(`insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday)
    values ('n1',$1,$2,$3, now() + interval '1 day','scheduled',1) returning id`, [ids.comp, ids.cor, ids.pal])).id;

  const next = await call('GET', '/matches/next', ana.token);
  assert.equal(next.body.match.id, mid); assert.equal(next.body.my_prediction, null);

  assert.equal((await call('PUT', `/matches/${mid}/prediction`, ana.token, {})).status, 400, 'sem resultado');
  assert.equal((await call('PUT', `/matches/${mid}/prediction`, ana.token, { home_goals: 1 })).status, 400, 'placar pela metade');
  assert.equal((await call('PUT', `/matches/${mid}/prediction`, ana.token, { pick: 'draw' })).body.pick, 'draw');
  const set = await call('PUT', `/matches/${mid}/prediction`, ana.token, { pick: 'away', home_goals: 2, away_goals: 1 });
  assert.equal(set.body.pick, 'home', 'o resultado vem do placar');
  assert.equal(set.body.points, null);

  const page = await call('GET', `/matches/${mid}`, bia.token);
  assert.equal(page.body.can_predict, true);
  assert.equal(page.body.my_prediction, null);
  assert.equal(page.body.crowd, null, 'ninguém vê a multidão antes do apito');
  assert.deepEqual(page.body.friends_predictions, [], 'nem o palpite dos amigos');
  assert.equal((await call('GET', `/matches/${mid}`, ana.token)).body.my_prediction.home_goals, 2);

  assert.equal((await call('DELETE', `/matches/${mid}/prediction`, ana.token)).status, 204);
  assert.equal((await call('DELETE', `/matches/${mid}/prediction`, ana.token)).status, 404);
  await call('PUT', `/matches/${mid}/prediction`, ana.token, { home_goals: 2, away_goals: 1 });
  await call('PUT', `/matches/${mid}/prediction`, bia.token, { pick: 'away' });

  // apito inicial: a API ainda diz "agendado", mas o relógio manda
  await q('update matches set kickoff_at = now() - interval \'1 minute\' where id=$1', [mid]);
  const lock = await call('PUT', `/matches/${mid}/prediction`, ana.token, { pick: 'away' });
  assert.equal(lock.status, 422); assert.match(lock.body.message, /palpites encerrados/);
  assert.equal((await call('DELETE', `/matches/${mid}/prediction`, ana.token)).status, 422);

  const live = await call('GET', `/matches/${mid}`, bia.token);
  assert.equal(live.body.match.status, 'live', 'ao vivo pelo relógio, sem consultar a API');
  assert.equal(live.body.can_predict, false);
  assert.deepEqual(live.body.crowd, { home: 1, draw: 0, away: 1, total: 2 });
  assert.equal(live.body.friends_predictions[0].username, 'ana');
  // dá para registrar o jogo enquanto ele rola
  assert.equal((await call('POST', '/logs', bia.token, { match_id: mid, watched_where: 'tv' })).status, 201);

  // fim de jogo 2 x 1: ana cravou (5), bia errou (0)
  await q(`update matches set status='finished', home_score=2, away_score=1 where id=$1`, [mid]);
  assert.equal((await call('GET', `/matches/${mid}`, ana.token)).body.my_prediction.points, 5);
  assert.equal((await call('GET', `/matches/${mid}`, bia.token)).body.my_prediction.points, 0);
  const notifs = await call('GET', '/notifications', ana.token);
  const n = notifs.body.items.find((x: any) => x.type === 'prediction');
  assert.equal(n.points, 5); assert.equal(n.match.home_score, 2);

  const prof = await call('GET', '/users/ana', bia.token);
  assert.equal(prof.body.pe_frio.bolao.pontos, 5);
  assert.equal(prof.body.pe_frio.bolao.exatos, 1);
  assert.equal(prof.body.pe_frio.bolao.aproveitamento, 100);

  const rank = await call('GET', '/rankings/bolao?scope=friends', bia.token);
  assert.deepEqual(rank.body.map((r: any) => [r.username, r.pontos]), [['ana', 5], ['bia', 0]]);
});

test('Índice de palpite e total aparecem no perfil e nos rankings', async () => {
  const caio = await dev('caio');
  await call('PATCH', '/me', caio.token, { username: 'caio', favorite_team_id: ids.cor });
  // 12 jogos: palpita vitória nos 6 primeiros (ganha 1, empata 1, perde 4); nos outros 6 o time faz 13 pontos => -50
  const res = ['V', 'D', 'D', 'D', 'E', 'D', 'V', 'V', 'V', 'V', 'E', 'D'];
  for (let i = 0; i < 12; i++) {
    const home = i % 2 === 0;
    const m = await q1(`insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday)
      values ($1,$2,$3,$4, now() + ($5 || ' hours')::interval,'scheduled',$6) returning id`,
      [`k${i}`, ids.comp, home ? ids.cor : ids.pal, home ? ids.pal : ids.cor, String(i + 2), 10 + i]);
    if (i < 6) assert.equal((await call('PUT', `/matches/${m.id}/prediction`, caio.token, { pick: home ? 'home' : 'away' })).status, 200);
    const tg = res[i] === 'V' ? 2 : res[i] === 'E' ? 1 : 0;
    const rg = res[i] === 'V' ? 0 : res[i] === 'E' ? 1 : 2;
    await q(`update matches set status='finished', home_score=$2, away_score=$3 where id=$1`, [m.id, home ? tg : rg, home ? rg : tg]);
  }
  const me = (await call('GET', '/users/caio', caio.token)).body.pe_frio;
  assert.equal(me.palpite.indice, -50);
  assert.equal(me.palpite.verdict, 'Pé-frio confirmado');
  assert.equal(me.palpite.jogos_vitoria, 6);
  assert.equal(me.palpite.vitorias_palpitadas, 1, 'palpitou vitória 6 vezes e o time só ganhou 1');
  assert.equal(me.total.indice, -50);
  assert.equal(me.total.componentes, 1);
  assert.equal(me.presenca.indice, null);

  const r = await call('GET', '/rankings/pe-frio?scope=team&metric=palpite', caio.token);
  assert.equal(r.body[0].username, 'caio'); assert.equal(r.body[0].indice, -50);
  assert.equal((await call('GET', '/rankings/pe-frio?scope=team&metric=presenca', caio.token)).body.length, 0, 'sem presença suficiente, fora desse ranking');
  assert.equal((await call('GET', '/rankings/pe-frio?scope=team', caio.token)).body[0].indice, -50);
});

// ───────────────────────── contas sem SMTP
test('esqueci a senha sem e-mail: código de recuperação de uso único', async () => {
  const reg = await call('POST', '/auth/register', undefined, { email: 'dani@exemplo.com', password: 'senhaforte1' });
  const code1 = reg.body.recovery_code as string;
  assert.match(code1, /^[0-9A-Z]{4}(-[0-9A-Z]{4}){3}$/);
  const oldToken = reg.body.token;
  assert.equal((await call('GET', '/me', oldToken)).status, 200);

  // código errado
  assert.equal((await call('POST', '/auth/recover', undefined, { email: 'dani@exemplo.com', recovery_code: 'AAAA-BBBB-CCCC-DDDD', new_password: 'novasenha99' })).status, 401);
  // código certo, digitado em minúsculas e sem hífens
  const sloppy = code1.toLowerCase().replace(/-/g, ' ');
  const rec = await call('POST', '/auth/recover', undefined, { email: 'DANI@exemplo.com', recovery_code: sloppy, new_password: 'novasenha99' });
  assert.equal(rec.status, 200);
  assert.notEqual(rec.body.recovery_code, code1, 'o código muda a cada uso');
  assert.equal((await call('POST', '/auth/login', undefined, { email: 'dani@exemplo.com', password: 'senhaforte1' })).status, 401, 'senha antiga não vale');
  assert.equal((await call('POST', '/auth/login', undefined, { email: 'dani@exemplo.com', password: 'novasenha99' })).status, 200);
  assert.equal((await call('GET', '/me', oldToken)).status, 401, 'sessão antiga encerrada');
  assert.equal((await call('GET', '/me', rec.body.token)).status, 200, 'sessão nova funciona');
  assert.equal((await call('POST', '/auth/recover', undefined, { email: 'dani@exemplo.com', recovery_code: code1, new_password: 'outrasenha11' })).status, 401, 'código antigo é de uso único');
  assert.equal((await call('POST', '/auth/recover', undefined, { email: 'ninguem@exemplo.com', recovery_code: code1, new_password: 'outrasenha11' })).status, 401, 'mesmo erro para e-mail inexistente');
  assert.equal((await call('POST', '/auth/recover', undefined, { email: 'dani@exemplo.com', recovery_code: rec.body.recovery_code, new_password: 'curta' })).status, 400);
});

test('troca de senha, novo código e proteção contra força bruta', async () => {
  const reg = await call('POST', '/auth/register', undefined, { email: 'edu@exemplo.com', password: 'senhaforte1' });
  const t = reg.body.token;
  assert.equal((await call('POST', '/me/password', t, { current_password: 'errada123', new_password: 'novasenha99' })).status, 401);
  const ch = await call('POST', '/me/password', t, { current_password: 'senhaforte1', new_password: 'novasenha99' });
  assert.equal(ch.status, 200);
  assert.equal((await call('GET', '/me', t)).status, 401, 'o token antigo cai');
  assert.equal((await call('GET', '/me', ch.body.token)).status, 200, 'o novo continua');
  assert.equal((await call('POST', '/auth/login', undefined, { email: 'edu@exemplo.com', password: 'novasenha99' })).status, 200);

  assert.equal((await call('POST', '/me/recovery-code', ch.body.token, { password: 'errada123' })).status, 401);
  const again = await call('POST', '/me/recovery-code', ch.body.token, { password: 'novasenha99' });
  assert.equal(again.status, 200);
  assert.notEqual(again.body.recovery_code, reg.body.recovery_code);
  assert.equal((await call('POST', '/auth/recover', undefined, { email: 'edu@exemplo.com', recovery_code: reg.body.recovery_code, new_password: 'qualquer123' })).status, 401, 'código antigo invalidado');

  // conta social não tem senha
  const d = await dev('social');
  assert.equal((await call('POST', '/me/password', d.token, { current_password: 'x', new_password: 'novasenha99' })).status, 422);

  // força bruta: 10 senhas erradas travam aquele e-mail por um tempo, mesmo com a senha certa
  for (let i = 0; i < 10; i++) {
    assert.equal((await call('POST', '/auth/login', undefined, { email: 'forca@exemplo.com', password: 'tentativa' + i + '!' })).status, 401);
  }
  assert.equal((await call('POST', '/auth/login', undefined, { email: 'forca@exemplo.com', password: 'tentativa10!' })).status, 429);
  // e o código de recuperação: 5 erros travam
  await call('POST', '/auth/register', undefined, { email: 'brute@exemplo.com', password: 'senhaforte1' });
  for (let i = 0; i < 5; i++) {
    assert.equal((await call('POST', '/auth/recover', undefined, { email: 'brute@exemplo.com', recovery_code: 'AAAA-BBBB-CCCC-DDD' + i, new_password: 'novasenha99' })).status, 401);
  }
  assert.equal((await call('POST', '/auth/recover', undefined, { email: 'brute@exemplo.com', recovery_code: 'AAAA-BBBB-CCCC-DDDE', new_password: 'novasenha99' })).status, 429);
});

test('admin: listar, suspender, gerar código de recuperação, estatísticas e uso da API', async () => {
  assert.equal((await call('GET', '/admin/users')).status, 401);
  const reg = await call('POST', '/auth/register', undefined, { email: 'fabi@exemplo.com', password: 'senhaforte1' });
  const id = reg.body.user.id as string;
  assert.equal((await call('GET', '/me', reg.body.token)).status, 200);

  const list = await call('GET', '/admin/users?q=fabi@', undefined, undefined, ADMIN);
  assert.equal(list.status, 200); assert.equal(list.body.length, 1);
  assert.equal(list.body[0].email, 'fabi@exemplo.com'); assert.equal(list.body[0].provider, 'email');

  // suspensão derruba a sessão na hora e bloqueia o login
  assert.equal((await call('POST', `/admin/users/${id}/ban`, undefined, { banned: true, reason: 'spam' }, ADMIN)).status, 200);
  const me = await call('GET', '/me', reg.body.token);
  assert.equal(me.status, 403); assert.equal(me.body.error, 'banned');
  assert.equal((await call('POST', '/auth/login', undefined, { email: 'fabi@exemplo.com', password: 'senhaforte1' })).status, 403);
  assert.equal((await call('POST', `/admin/users/${id}/ban`, undefined, { banned: false }, ADMIN)).status, 200);
  assert.equal((await call('POST', '/auth/login', undefined, { email: 'fabi@exemplo.com', password: 'senhaforte1' })).status, 200);

  // suporte: o usuário perdeu a senha e o código; o admin gera um novo e passa pelo chat
  const gen = await call('POST', `/admin/users/${id}/recovery-code`, undefined, {}, ADMIN);
  assert.equal(gen.status, 200);
  const rec = await call('POST', '/auth/recover', undefined, { email: 'fabi@exemplo.com', recovery_code: gen.body.recovery_code, new_password: 'recuperada99' });
  assert.equal(rec.status, 200);
  const d = await dev('socialadmin');
  assert.equal((await call('POST', `/admin/users/${d.user.id}/recovery-code`, undefined, {}, ADMIN)).status, 422, 'conta social não tem senha');

  const st = await call('GET', '/admin/stats', undefined, undefined, ADMIN);
  assert.ok(st.body.users >= 5);
  assert.equal((await call('GET', '/admin/api-usage', undefined, undefined, ADMIN)).status, 200);

  assert.equal((await call('DELETE', `/admin/users/${id}`, undefined, undefined, ADMIN)).status, 204);
  assert.equal((await call('POST', '/auth/login', undefined, { email: 'fabi@exemplo.com', password: 'recuperada99' })).status, 401);
});
