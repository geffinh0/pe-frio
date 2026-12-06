import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';

process.env.JWT_SECRET = 'x'.repeat(40);
process.env.ALLOW_DEV_LOGIN = 'true';
process.env.UPLOAD_DIR = '/tmp/pefrio-test-uploads';
const url = process.env.TEST_DATABASE_URL;
if (!url || !/_test$/.test(new URL(url).pathname.slice(1))) {
  throw new Error('Defina TEST_DATABASE_URL apontando para um banco cujo nome termina em _test (ele é apagado a cada execução)');
}
process.env.DATABASE_URL = url;

const { pool, q, q1 } = await import('../src/db.js');
const { migrate } = await import('../src/migrate.js');
const { buildApp } = await import('../src/app.js');
const { maskProfanity } = await import('../src/profanity.js');

let app: Awaited<ReturnType<typeof buildApp>>;
const ids: Record<string, number> = {};

async function call(method: string, path: string, token?: string, body?: unknown, headers: Record<string, string> = {}) {
  const res = await app.inject({
    method: method as any, url: '/v1' + path, payload: body as any,
    headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers },
  });
  return { status: res.statusCode, body: res.body ? safeJson(res.body) : null };
}
const safeJson = (s: string) => { try { return JSON.parse(s); } catch { return s; } };
async function login(name: string) {
  const r = await call('POST', '/auth/dev', undefined, { name });
  assert.equal(r.status, 200);
  return r.body as { token: string; user: any; isNew: boolean };
}

before(async () => {
  await pool.query('drop schema public cascade; create schema public;');
  await migrate(undefined, () => {});
  const team = async (n: string, s: string) => (await q1('insert into teams (external_id,name,short_name,slug) values ($1,$2,$3,$4) returning id', [s, n, s.toUpperCase(), s])).id;
  ids.cor = await team('Corinthians', 'cor'); ids.pal = await team('Palmeiras', 'pal');
  const comp = (await q1(`insert into competitions (external_id,name,season,type) values ('bsa','Série A',2026,'liga') returning id`)).id;
  const match = async (ext: string, status: string, hs: number | null, as: number | null, day: number) =>
    (await q1(`insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,home_score,away_score,matchday)
               values ($1,$2,$3,$4, now() - interval '3 hours', $5, $6, $7, $8) returning id`, [ext, comp, ids.cor, ids.pal, status, hs, as, day])).id;
  ids.fin = await match('m1', 'finished', 2, 1, 1);
  ids.fut = (await q1(`insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday)
                       values ('m2',$1,$2,$3, now() + interval '2 days','scheduled',2) returning id`, [comp, ids.pal, ids.cor])).id;
  ids.player = (await q1(`insert into players (external_id,name,position,team_id) values ('p1','Fulano','ATA',$1) returning id`, [ids.cor])).id;
  await q('insert into lineups (match_id, player_id, team_id, role) values ($1,$2,$3,$4)', [ids.fin, ids.player, ids.cor, 'titular']);
  app = await buildApp({ logger: false });
});
after(async () => { await app.close(); await pool.end(); });

test('profanity: mascara sem quebrar acentos', () => {
  assert.equal(maskProfanity('Que merda de juiz, foda!'), 'Que ***** de juiz, ****!');
  assert.equal(maskProfanity('futebol é paixão, desgraça não'), 'futebol é paixão, ******** não');
  assert.equal(maskProfanity('computador'), 'computador');
});

test('login por e-mail e senha', async () => {
  assert.equal((await call('POST', '/auth/register', undefined, { email: 'a@b.com', password: 'curta' })).status, 400);
  assert.equal((await call('POST', '/auth/register', undefined, { email: 'nao-e-email', password: 'senhaforte1' })).status, 400);

  const reg = await call('POST', '/auth/register', undefined, { email: ' Zeca@Exemplo.com ', password: 'senhaforte1' });
  assert.equal(reg.status, 200);
  assert.equal(reg.body.isNew, true);
  assert.match(reg.body.recovery_code, /^[0-9A-Z]{4}(-[0-9A-Z]{4}){3}$/, 'código de recuperação mostrado no cadastro');
  assert.equal((await call('GET', '/me', reg.body.token)).status, 200);
  assert.equal((await call('POST', '/auth/register', undefined, { email: 'zeca@exemplo.com', password: 'outrasenha1' })).status, 409, 'e-mail repetido, sem diferenciar maiúsculas');

  const ok = await call('POST', '/auth/login', undefined, { email: 'ZECA@exemplo.com', password: 'senhaforte1' });
  assert.equal(ok.status, 200);
  assert.equal(ok.body.user.id, reg.body.user.id);
  assert.equal((await call('POST', '/auth/login', undefined, { email: 'zeca@exemplo.com', password: 'senhaerrada1' })).status, 401);
  const unknown = await call('POST', '/auth/login', undefined, { email: 'ninguem@exemplo.com', password: 'senhaforte1' });
  assert.equal(unknown.status, 401);
  assert.equal(unknown.body.message, 'E-mail ou senha incorretos.');
  const stored = await q1("select password_hash from auth_identities where provider='email'");
  assert.ok(stored.password_hash.startsWith('scrypt$'), 'senha nunca fica em texto puro');
});

test('rotas protegidas exigem login', async () => {
  assert.equal((await call('GET', '/me')).status, 401);
  assert.equal((await call('GET', '/feed', 'token-invalido')).status, 401);
});

test('fluxo completo: onboarding, registro, social, bloqueio, LGPD', async () => {
  const ana = await login('ana'); const bia = await login('bia');
  assert.equal(ana.isNew, true);
  assert.equal((await login('ana')).isNew, false);

  // onboarding
  assert.equal((await call('GET', '/me', ana.token)).body.needs_onboarding, true);
  assert.equal((await call('PATCH', '/me', ana.token, { username: 'ana', favorite_team_id: ids.cor, bio: 'torcedora' })).status, 200);
  assert.equal((await call('PATCH', '/me', bia.token, { username: 'bia', favorite_team_id: ids.cor })).status, 200);
  assert.equal((await call('PATCH', '/me', bia.token, { username: 'ana' })).status, 409, '@usuário único');
  assert.equal((await call('PATCH', '/me', bia.token, { username: 'Nome Inválido' })).status, 400);
  assert.equal((await call('GET', '/username-available?u=zzz', ana.token)).body.available, true);

  // registro: jogo futuro é bloqueado pelo banco
  const fut = await call('POST', '/logs', ana.token, { match_id: ids.fut, watched_where: 'tv' });
  assert.equal(fut.status, 422); assert.match(fut.body.message, /já começou/);

  const log = await call('POST', '/logs', ana.token, { match_id: ids.fin, watched_where: 'bar', rating: 4.5, review: 'Que merda de arbitragem, mas ganhamos @bia' });
  assert.equal(log.status, 201);
  assert.equal(log.body.review, 'Que ***** de arbitragem, mas ganhamos @bia', 'filtro de palavrão');
  assert.equal(log.body.is_late, false);
  assert.equal((await call('POST', '/logs', ana.token, { match_id: ids.fin, watched_where: 'tv' })).status, 409);
  assert.equal((await call('POST', '/logs', ana.token, { match_id: ids.fin, watched_where: 'tv', rating: 4.3 })).status, 400, 'nota em passos de 0,5');
  const logId = log.body.id;

  // menção chega como notificação
  const nb = await call('GET', '/notifications', bia.token);
  assert.ok(nb.body.items.some((n: any) => n.type === 'mention'));

  // nota dos jogadores
  assert.equal((await call('PUT', `/matches/${ids.fin}/ratings`, ana.token, { ratings: [{ player_id: ids.player, score: 8.5 }] })).status, 200);
  assert.equal((await call('PUT', `/matches/${ids.fin}/ratings`, bia.token, { ratings: [{ player_id: ids.player, score: 7 }] })).status, 422, 'bia não registrou o jogo');

  // seguir + feed
  assert.equal((await call('GET', '/feed', bia.token)).body.items.length, 0);
  assert.equal((await call('PUT', '/users/ana/follow', bia.token)).status, 200);
  const feed = await call('GET', '/feed', bia.token);
  assert.equal(feed.body.items.length, 1); assert.equal(feed.body.follows_anyone, true);
  assert.equal(feed.body.items[0].author.username, 'ana');

  // curtir e comentar (resposta em 1 nível)
  assert.equal((await call('PUT', `/logs/${logId}/like`, bia.token)).body.likes_count, 1);
  assert.equal((await call('PUT', `/logs/${logId}/like`, bia.token)).body.likes_count, 1, 'idempotente');
  const c1 = await call('POST', `/logs/${logId}/comments`, bia.token, { body: 'Craque!' });
  const c2 = await call('POST', `/logs/${logId}/comments`, ana.token, { body: 'valeu', parent_id: c1.body.id });
  assert.equal(c2.status, 201);
  assert.equal((await call('POST', `/logs/${logId}/comments`, ana.token, { body: 'x', parent_id: c2.body.id })).status, 422, '2º nível recusado');
  const comments = await call('GET', `/logs/${logId}/comments`, ana.token);
  assert.equal(comments.body.length, 1); assert.equal(comments.body[0].replies.length, 1);
  const na = await call('GET', '/notifications', ana.token);
  assert.ok(na.body.unread_count >= 2 && ['like', 'comment'].every((t) => na.body.items.some((n: any) => n.type === t)));
  await call('POST', '/notifications/read', ana.token, {});
  assert.equal((await call('GET', '/notifications', ana.token)).body.unread_count, 0);

  // página do jogo
  const page = await call('GET', `/matches/${ids.fin}`, bia.token);
  assert.equal(page.body.boletim.length, 1);
  assert.equal(page.body.friends.length, 1);
  assert.equal(page.body.reviews.length, 1);
  assert.equal(page.body.my_log, null);

  // perfil e índice (amostra pequena => sem veredito)
  const prof = await call('GET', '/users/ana', bia.token);
  assert.equal(prof.body.followed_by_me, true); assert.equal(prof.body.followers_count, 1); assert.equal(prof.body.logs_count, 1);
  assert.equal(prof.body.pe_frio.total.indice, null);
  assert.match(prof.body.pe_frio.presenca.hint, /pelo menos 5/);
  assert.equal(prof.body.pe_frio.palpite, null);
  assert.equal(prof.body.pe_frio.bolao.pontos, 0);
  const diary = await call('GET', '/users/ana/logs?tab=reviews', bia.token);
  assert.equal(diary.body.items.length, 1);

  // busca, sugestões, rankings
  assert.equal((await call('GET', '/search?q=an', bia.token)).body.users.length, 1);
  assert.equal((await call('GET', '/suggestions', bia.token)).status, 200);
  assert.equal((await call('GET', '/rankings/pe-frio?scope=team', bia.token)).status, 200);
  assert.equal((await call('GET', '/rankings/players', bia.token)).status, 200);
  assert.equal((await call('GET', '/feed?tab=hot', bia.token)).body.items.length, 1);

  // só o dono edita
  assert.equal((await call('PATCH', `/logs/${logId}`, bia.token, { rating: 1 })).status, 403);
  assert.equal((await call('PATCH', `/logs/${logId}`, ana.token, { rating: 5 })).body.rating, 5);

  // denúncia
  assert.equal((await call('POST', '/reports', bia.token, { target_type: 'watch_log', target_id: logId, reason: 'ofensivo' })).status, 201);

  // bloqueio some nos dois sentidos e desfaz o follow
  assert.equal((await call('PUT', '/blocks/ana', bia.token, {})).status, 200);
  assert.equal((await call('GET', '/users/ana', bia.token)).status, 404);
  assert.equal((await call('GET', '/users/bia', ana.token)).status, 404);
  assert.equal((await call('GET', '/feed', bia.token)).body.items.length, 0);
  assert.equal((await call('GET', `/logs/${logId}`, bia.token)).status, 404);
  assert.equal((await q1('select followers_count from profiles where username=$1', ['ana'])).followers_count, 0);
  await call('DELETE', '/blocks/ana', bia.token);
  assert.equal((await call('GET', '/users/ana', bia.token)).status, 200);

  // avatar (PNG mínimo) e rejeição de arquivo que não é imagem
  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(32)]);
  const up = await call('POST', '/me/avatar', ana.token, png as any, { 'content-type': 'image/png' });
  assert.equal(up.status, 200); assert.match(up.body.avatar_url, /\/uploads\/.+\.png$/);
  const file = await app.inject({ method: 'GET', url: new URL(up.body.avatar_url).pathname });
  assert.equal(file.statusCode, 200);
  assert.equal((await call('POST', '/me/avatar', ana.token, Buffer.alloc(40, 1) as any, { 'content-type': 'image/png' })).status, 415);

  // LGPD: excluir conta apaga tudo
  assert.equal((await call('DELETE', '/me', ana.token)).status, 204);
  assert.equal((await q1('select count(*)::int n from watch_logs')).n, 0);
  assert.equal((await q1('select count(*)::int n from auth_identities where provider=$1 and subject=$2', ['dev', 'ana'])).n, 0);
});

test('importação do onboarding não vira post no feed e não é tardia', async () => {
  const cris = await login('cris'); const dan = await login('dan');
  await call('PATCH', '/me', cris.token, { username: 'cris', favorite_team_id: ids.cor });
  await call('PATCH', '/me', dan.token, { username: 'dan' });
  await call('PUT', '/users/cris/follow', dan.token);
  const r = await call('POST', '/logs/import', cris.token, { match_ids: [ids.fin, ids.fut] });
  assert.equal(r.body.imported, 1, 'jogo futuro ignorado');
  assert.equal((await call('GET', '/feed', dan.token)).body.items.length, 0, 'import fora do feed');
  assert.equal((await q1('select is_late, is_import from watch_logs where user_id=$1', [cris.user.id])).is_import, true);
});
