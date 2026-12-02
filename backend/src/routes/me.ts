import type { FastifyInstance } from 'fastify';
import { mkdir, writeFile, unlink } from 'node:fs/promises';
import { readFile } from 'node:fs/promises';
import { join, basename } from 'node:path';
import { z } from 'zod';
import { requireAuth } from '../auth.js';
import { config } from '../config.js';
import { HttpError, notFound, username } from '../http.js';
import { maskProfanity } from '../profanity.js';
import { q, q1 } from '../db.js';

const patch = z.object({
  username: username.optional(),
  display_name: z.string().max(40).nullable().optional(),
  bio: z.string().max(160).nullable().optional(),
  favorite_team_id: z.number().int().positive().nullable().optional(),
});

function sniffImage(b: Buffer): 'jpg' | 'png' | 'webp' | null {
  if (b.length > 12 && b[0] === 0xff && b[1] === 0xd8) return 'jpg';
  if (b.length > 12 && b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'png';
  if (b.length > 12 && b.subarray(0, 4).toString() === 'RIFF' && b.subarray(8, 12).toString() === 'WEBP') return 'webp';
  return null;
}

export async function uploadsRoutes(app: FastifyInstance) {
  // arquivos enviados (avatares). Em produção o Caddy/Nginx também pode servir /uploads direto do volume.
  app.get('/uploads/:file', async (req, reply) => {
    const { file } = req.params as { file: string };
    if (!/^[a-f0-9-]+-\d+\.(jpg|png|webp)$/.test(file)) throw notFound('Arquivo');
    const buf = await readFile(join(config.uploadDir, 'avatars', basename(file))).catch(() => null);
    if (!buf) throw notFound('Arquivo');
    return reply.header('cache-control', 'public, max-age=31536000, immutable')
      .type(file.endsWith('png') ? 'image/png' : file.endsWith('webp') ? 'image/webp' : 'image/jpeg').send(buf);
  });
}

export async function meRoutes(app: FastifyInstance) {
  app.register(async (r) => {
    r.addHook('preHandler', requireAuth);

    r.get('/me', async (req) => {
      const p = await q1('select * from profiles where id=$1', [req.userId]);
      if (!p) throw notFound('Perfil');
      return { ...p, needs_onboarding: !p.favorite_team_id };
    });

    r.patch('/me', async (req) => {
      const b = patch.parse(req.body);
      const bio = b.bio === undefined ? undefined : b.bio === null ? null : maskProfanity(b.bio);
      const p = await q1(
        `update profiles set
           username = coalesce($2, username),
           display_name = case when $3::boolean then $4 else display_name end,
           bio = case when $5::boolean then $6 else bio end,
           favorite_team_id = case when $7::boolean then $8 else favorite_team_id end
         where id = $1 returning *`,
        [req.userId, b.username ?? null,
         b.display_name !== undefined, b.display_name ?? null,
         bio !== undefined, bio ?? null,
         b.favorite_team_id !== undefined, b.favorite_team_id ?? null]);
      return { ...p, needs_onboarding: !p.favorite_team_id };
    });

    r.get('/username-available', async (req) => {
      const { u } = z.object({ u: z.string() }).parse(req.query);
      const ok = /^[a-z0-9_]{3,20}$/.test(u) && !(await q1('select 1 from profiles where username=$1 and id<>$2', [u, req.userId]));
      return { available: ok };
    });

    // corpo = bytes da imagem (Content-Type image/*), até 2 MB
    r.post('/me/avatar', { bodyLimit: 2 * 1024 * 1024 }, async (req) => {
      const buf = req.body as Buffer;
      const ext = Buffer.isBuffer(buf) ? sniffImage(buf) : null;
      if (!ext) throw new HttpError(415, 'unsupported_media', 'Envie uma imagem JPG, PNG ou WebP de até 2 MB.');
      await mkdir(join(config.uploadDir, 'avatars'), { recursive: true });
      const name = `${req.userId}-${Date.now()}.${ext}`;
      await writeFile(join(config.uploadDir, 'avatars', name), buf);
      const old = await q1<{ avatar_url: string | null }>('select avatar_url from profiles where id=$1', [req.userId]);
      const p = await q1('update profiles set avatar_url=$2 where id=$1 returning *', [req.userId, `${config.publicUrl}/uploads/${name}`]);
      const oldName = old?.avatar_url?.split('/uploads/')[1];
      if (oldName && /^[a-f0-9-]+-\d+\.(jpg|png|webp)$/.test(oldName)) await unlink(join(config.uploadDir, 'avatars', oldName)).catch(() => {});
      return p;
    });

    r.post('/me/device-token', async (req) => {
      const b = z.object({ token: z.string().min(10).max(4096), platform: z.enum(['android', 'ios']) }).parse(req.body);
      await q(`insert into device_tokens (token, user_id, platform) values ($1,$2,$3)
               on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, updated_at = now()`,
        [b.token, req.userId, b.platform]);
      return { ok: true };
    });

    r.delete('/me/device-token', async (req) => {
      const b = z.object({ token: z.string() }).parse(req.body);
      await q('delete from device_tokens where token=$1 and user_id=$2', [b.token, req.userId]);
      return { ok: true };
    });

    // LGPD / exigência das lojas: exclui a conta e tudo que depende dela (cascade)
    r.delete('/me', async (req, reply) => {
      const old = await q1<{ avatar_url: string | null }>('select avatar_url from profiles where id=$1', [req.userId]);
      await q('delete from profiles where id=$1', [req.userId]);
      const oldName = old?.avatar_url?.split('/uploads/')[1];
      if (oldName && /^[a-f0-9-]+-\d+\.(jpg|png|webp)$/.test(oldName)) await unlink(join(config.uploadDir, 'avatars', oldName)).catch(() => {});
      return reply.code(204).send();
    });
  });
}
