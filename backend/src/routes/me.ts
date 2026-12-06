import type { FastifyInstance } from 'fastify';
import { mkdir, writeFile, unlink } from 'node:fs/promises';
import { readFile } from 'node:fs/promises';
import { join, basename } from 'node:path';
import { z } from 'zod';
import { invalidateAccountCache, requireAuth, signToken } from '../auth.js';
import { checkSecret, hashSecret, newRecoveryCode, normalizeRecoveryCode } from '../passwords.js';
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

    // ───────── Conta (só para quem entra com e-mail e senha)
    const emailIdentity = async (userId: string) => {
      const row = await q1<{ password_hash: string }>("select password_hash from auth_identities where user_id=$1 and provider='email'", [userId]);
      if (!row) throw new HttpError(422, 'rule_violation', 'Sua conta usa login com Google ou Apple, que não tem senha aqui.');
      return row;
    };

    // Troca a senha. Encerra as outras sessões e devolve um token novo para este aparelho continuar logado.
    r.post('/me/password', async (req) => {
      const b = z.object({ current_password: z.string().min(1), new_password: z.string().min(8, 'A senha precisa ter pelo menos 8 caracteres.').max(128) }).parse(req.body);
      const row = await emailIdentity(req.userId);
      if (!(await checkSecret(b.current_password, row.password_hash))) throw new HttpError(401, 'invalid_credentials', 'Senha atual incorreta.');
      await q("update auth_identities set password_hash=$2 where user_id=$1 and provider='email'", [req.userId, await hashSecret(b.new_password)]);
      await q('update profiles set tokens_valid_after = $2 where id=$1', [req.userId, new Date()]);
      invalidateAccountCache(req.userId);
      return { token: await signToken(req.userId) };
    });

    // Gera um NOVO código de recuperação (o anterior deixa de valer). Também serve para contas antigas, sem código.
    r.post('/me/recovery-code', async (req) => {
      const b = z.object({ password: z.string().min(1) }).parse(req.body);
      const row = await emailIdentity(req.userId);
      if (!(await checkSecret(b.password, row.password_hash))) throw new HttpError(401, 'invalid_credentials', 'Senha incorreta.');
      const code = newRecoveryCode();
      await q("update auth_identities set recovery_hash=$2 where user_id=$1 and provider='email'", [req.userId, await hashSecret(normalizeRecoveryCode(code))]);
      return { recovery_code: code };
    });

    // LGPD / exigência das lojas: exclui a conta e tudo que depende dela (cascade)
    r.delete('/me', async (req, reply) => {
      const old = await q1<{ avatar_url: string | null }>('select avatar_url from profiles where id=$1', [req.userId]);
      await q('delete from profiles where id=$1', [req.userId]);
      invalidateAccountCache(req.userId);
      const oldName = old?.avatar_url?.split('/uploads/')[1];
      if (oldName && /^[a-f0-9-]+-\d+\.(jpg|png|webp)$/.test(oldName)) await unlink(join(config.uploadDir, 'avatars', oldName)).catch(() => {});
      return reply.code(204).send();
    });
  });
}
