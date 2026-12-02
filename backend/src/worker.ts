// Worker: faz o papel do pg_cron + Edge Function do desenho original.
//  • calendário da temporada: 1x por dia
//  • em dia de jogo: a cada 15 min só os jogos de hoje/amanhã
//  • estatísticas de jogo (nota média/boletim): a cada 10 min em dia de jogo, 1x por hora fora dele
//  • push (FCM): a cada 20 s
import { config } from './config.js';
import { migrate } from './migrate.js';
import { pool, q1 } from './db.js';
import { syncCalendar, syncToday } from './football/footballData.js';
import { flushPushes } from './push.js';

const log = (...a: unknown[]) => console.log(new Date().toISOString(), ...a);
const safe = (name: string, fn: () => Promise<unknown>) => async () => {
  try { const r = await fn(); if (r) log(name, r); } catch (e) { console.error(new Date().toISOString(), name, 'falhou:', (e as Error).message); }
};

const gameWindow = async () => !!(await q1(
  `select 1 from matches where kickoff_at between now() - interval '3 hours' and now() + interval '30 minutes'
     and status <> 'postponed' limit 1`));

let lastStats = 0;
const jobs = {
  calendar: safe('calendário', async () => {
    if (!config.footballDataToken) return;
    let n = 0;
    for (const code of config.syncCompetitions) { n += await syncCalendar(code); await new Promise((r) => setTimeout(r, 7000)); } // 10 chamadas/min no plano grátis
    return `${n} jogos`;
  }),
  today: safe('jogos de hoje', async () => {
    if (!config.footballDataToken || !(await gameWindow())) return;
    let n = 0;
    for (const code of config.syncCompetitions) { n += await syncToday(code); await new Promise((r) => setTimeout(r, 7000)); }
    return `${n} jogos`;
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
log('worker no ar. FOOTBALL_DATA_TOKEN', config.footballDataToken ? 'configurado' : 'AUSENTE (sem sincronização)', '| FCM', config.fcmServiceAccount ? 'configurado' : 'ausente (sem push)');

void jobs.calendar();
setInterval(jobs.calendar, 24 * 3600e3);
setInterval(jobs.today, 15 * 60e3);
setInterval(jobs.stats, 10 * 60e3);
setInterval(jobs.push, 20e3);

const stop = async () => { await pool.end(); process.exit(0); };
process.on('SIGTERM', stop);
process.on('SIGINT', stop);
