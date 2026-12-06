import Fastify from 'fastify';
import cors from '@fastify/cors';
import rateLimit from '@fastify/rate-limit';
import { config } from './config.js';
import { pool } from './db.js';
import { realVerifiers, type Verifiers } from './auth.js';
import { installErrorHandler } from './http.js';
import { authRoutes } from './routes/auth.js';
import { meRoutes, uploadsRoutes } from './routes/me.js';
import { footballRoutes } from './routes/football.js';
import { logsRoutes } from './routes/logs.js';
import { predictionsRoutes } from './routes/predictions.js';
import { socialRoutes } from './routes/social.js';
import { adminRoutes } from './routes/admin.js';

export async function buildApp(opts: { verifiers?: Verifiers; logger?: boolean } = {}) {
  const app = Fastify({ logger: opts.logger ?? true, trustProxy: true });
  installErrorHandler(app);

  await app.register(cors, { origin: config.corsOrigin === '*' ? true : config.corsOrigin.split(',') });
  await app.register(rateLimit, { max: 300, timeWindow: '1 minute' });

  // corpo binário só para o upload de avatar
  app.addContentTypeParser(['image/jpeg', 'image/png', 'image/webp'], { parseAs: 'buffer' }, (_req, body, done) => done(null, body));

  app.get('/health', async () => {
    await pool.query('select 1');
    return { ok: true };
  });

  await app.register(uploadsRoutes); // /uploads/<arquivo> (fora do /v1, é a URL pública dos avatares)

  await app.register(async (v1) => {
    await v1.register(authRoutes, { verifiers: opts.verifiers ?? realVerifiers });
    await v1.register(meRoutes);
    await v1.register(footballRoutes);
    await v1.register(logsRoutes);
    await v1.register(predictionsRoutes);
    await v1.register(socialRoutes);
    await v1.register(adminRoutes);
  }, { prefix: '/v1' });

  return app;
}
