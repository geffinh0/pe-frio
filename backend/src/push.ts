import { readFileSync } from 'node:fs';
import { config } from './config.js';
import { q } from './db.js';

type Messaging = { sendEach(msgs: any[]): Promise<{ responses: { success: boolean; error?: { code?: string } }[] }> };
let messaging: Messaging | null | undefined;

async function getMessaging(): Promise<Messaging | null> {
  if (messaging !== undefined) return messaging;
  if (!config.fcmServiceAccount) return (messaging = null);
  const { initializeApp, cert } = await import('firebase-admin/app');
  const { getMessaging } = await import('firebase-admin/messaging');
  const raw = config.fcmServiceAccount.trim().startsWith('{') ? config.fcmServiceAccount : readFileSync(config.fcmServiceAccount, 'utf8');
  initializeApp({ credential: cert(JSON.parse(raw)) });
  return (messaging = getMessaging() as unknown as Messaging);
}

export function pushText(n: { type: string; actor?: string | null; home?: string; away?: string; hs?: number; as?: number; points?: number | null }) {
  const who = n.actor ? `@${n.actor}` : 'Alguém';
  switch (n.type) {
    case 'follow': return { title: 'Novo seguidor', body: `${who} começou a te seguir` };
    case 'like': return { title: 'Curtida', body: `${who} curtiu sua resenha` };
    case 'comment': return { title: 'Comentário', body: `${who} comentou no seu registro` };
    case 'mention': return { title: 'Menção', body: `${who} te mencionou` };
    case 'final_whistle': return { title: 'Fim de jogo!', body: `${n.home} ${n.hs} x ${n.as} ${n.away}. Você viu? Registre agora` };
    case 'prediction': {
      const game = `${n.home} ${n.hs} x ${n.as} ${n.away}`;
      if (n.points === 5) return { title: 'Na mosca! 🎯', body: `Você cravou ${game}. +5 pontos` };
      if (n.points === 3) return { title: 'Acertou o resultado ✅', body: `${game}. +3 pontos` };
      return { title: 'Palpite errado 😬', body: `${game}. Dessa vez não deu` };
    }
    default: return { title: 'Pé-Frio', body: 'Você tem novidades' };
  }
}

/** Envia os pushes pendentes. Sem FCM configurado, só marca como processado. Retorna quantos enviou. */
export async function flushPushes(limit = 200): Promise<number> {
  const msg = await getMessaging();
  const rows = await q(
    `select n.id, n.type, a.username as actor, ht.short_name as home, awt.short_name as away, m.home_score as hs, m.away_score as "as",
            n.user_id, n.watch_log_id, n.match_id,
            (select pr.points from predictions pr where pr.user_id = n.user_id and pr.match_id = n.match_id and n.type = 'prediction') as points
     from notifications n
     left join profiles a on a.id = n.actor_id
     left join matches m on m.id = coalesce(n.match_id, (select match_id from watch_logs where id = n.watch_log_id))
     left join teams ht on ht.id = m.home_team_id left join teams awt on awt.id = m.away_team_id
     where n.pushed_at is null and n.created_at > now() - interval '1 day'
     order by n.created_at limit $1`, [limit]);
  if (!rows.length) return 0;
  let sent = 0;
  if (msg) {
    const tokens = await q('select token, user_id from device_tokens where user_id = any($1::uuid[])', [rows.map((r: any) => r.user_id)]);
    const batch: { to: string; message: any }[] = [];
    for (const r of rows as any[]) {
      const t = pushText(r);
      for (const d of tokens.filter((x: any) => x.user_id === r.user_id)) {
        batch.push({ to: d.token, message: {
          token: d.token, notification: t,
          data: { type: r.type, watch_log_id: r.watch_log_id ?? '', match_id: String(r.match_id ?? '') },
        } });
      }
    }
    for (let i = 0; i < batch.length; i += 500) {
      const part = batch.slice(i, i + 500);
      const res = await msg.sendEach(part.map((b) => b.message));
      const dead: string[] = [];
      res.responses.forEach((r, k) => {
        if (r.success) sent++;
        else if (r.error?.code === 'messaging/registration-token-not-registered') dead.push(part[k].to);
      });
      if (dead.length) await q('delete from device_tokens where token = any($1::text[])', [dead]);
    }
  }
  await q('update notifications set pushed_at = now() where id = any($1::uuid[])', [rows.map((r: any) => r.id)]);
  return sent;
}
