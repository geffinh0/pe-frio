// Worker: faz o papel do pg_cron + Edge Function do desenho original.
//  • sincronização de jogos: agendador econômico (ver football/scheduler.ts). Sem placar ao vivo.
//  • estatísticas de jogo (nota média / boletim): a cada 10 min em dia de jogo, 1x por hora fora dele
//  • push (FCM): a cada 20 s (só consulta o banco local)
import { config } from './config.js';
import { migrate } from './migrate.js';
import { pool, q1 } from './db.js';
import { syncCalendar, syncToday } from './football/footballData.js';
import { defaultSyncConfig, syncTick, type SyncDeps } from './football/scheduler.js';
import { flushPushes } from './push.js';

const log = (...a: unknown[]) => console.log(new Date().toISOString(), ...a);
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const safe = (name: string, fn: () => Promise<unknown>) => async () => {
  try { const r = await fn(); if (r) log(name, r); } catch (e) { console.error(new Date().toISOString(), name, 'falhou:', (e as Error).message); }
};

const gameWindow = async () => !!(await q1(
  `select 1 from matches where kickoff_at between now() - interval '3 hours' and now() + interval '30 minutes'
     and status <> 'postponed' limit 1`));

// football-data.org gratuito: 10 chamadas/min. O espaço de 7 s entre chamadas mantém folga.
const deps: SyncDeps = {
  now: () => new Date(),
  calendar: async (code) => { const n = await syncCalendar(code); await sleep(7000); return n; },
  results: async (code) => { const n = await syncToday(code); await sleep(7000); return n; },
};
const syncCfg = defaultSyncConfig(config.syncCompetitions, config.apiDailyBudget);

let lastStats = 0;
const jobs = {
  sync: safe('sync', async () => {
    if (!config.footballDataToken) return;
    const did = await syncTick(deps, syncCfg);
    return did.length ? did.join(' | ') : undefined;
  }),
  stats: safe('estatísticas', async () => {
    const day = await gameWindow();
    if (!day && Date.now() - lastStats < 3600e3) return;
    lastStats = Date.now();
    await pool.query('select refresh_match_stats()');
  }),
  push: safe('push', async () => { const n = await flushPushes(); return n ? `${n} enviados` : undefined; }),
};

await migrate();
log('worker no ar. FOOTBALL_DATA_TOKEN', config.footballDataToken ? 'configurado' : 'AUSENTE (sem sincronização)',
  '| orçamento', config.apiDailyBudget, 'chamadas/dia | FCM', config.fcmServiceAccount ? 'configurado' : 'ausente (sem push)');

void jobs.sync();
setInterval(jobs.sync, 60e3);   // o tique só consulta o banco; só chama a API quando há motivo
setInterval(jobs.stats, 10 * 60e3);
setInterval(jobs.push, 20e3);

const stop = async () => { await pool.end(); process.exit(0); };
process.on('SIGTERM', stop);
process.on('SIGINT', stop);
