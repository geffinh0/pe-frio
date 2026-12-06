const env = process.env;
const list = (v?: string) => (v ?? '').split(',').map((s) => s.trim()).filter(Boolean);

export const config = {
  port: Number(env.PORT ?? 3000),
  databaseUrl: env.DATABASE_URL ?? 'postgres://postgres:postgres@localhost:5432/pefrio',
  jwtSecret: env.JWT_SECRET ?? '',
  jwtTtlDays: Number(env.JWT_TTL_DAYS ?? 60),
  googleClientIds: list(env.GOOGLE_CLIENT_IDS),
  appleClientId: env.APPLE_CLIENT_ID ?? '',
  allowDevLogin: env.ALLOW_DEV_LOGIN === 'true',
  publicUrl: (env.PUBLIC_URL ?? 'http://localhost:3000').replace(/\/$/, ''),
  uploadDir: env.UPLOAD_DIR ?? './uploads',
  corsOrigin: env.CORS_ORIGIN ?? '*',
  footballDataToken: env.FOOTBALL_DATA_TOKEN ?? '',
  // códigos football-data.org: BSA = Brasileirão Série A
  syncCompetitions: list(env.SYNC_COMPETITIONS ?? 'BSA'),
  // tentativas de login/cadastro por minuto e por IP (a trava por e-mail é separada, em passwords.ts)
  authRateLimitPerMin: Number(env.AUTH_RATE_LIMIT_PER_MIN ?? 20),
  // teto de chamadas por dia à API de futebol (o agendador usa ~10 num dia de rodada)
  apiDailyBudget: Number(env.API_DAILY_BUDGET ?? 60),
  fcmServiceAccount: env.FCM_SERVICE_ACCOUNT ?? '', // caminho do JSON ou o JSON inline
  migrationsDir: env.MIGRATIONS_DIR ?? './db/migrations',
};

export function assertProdConfig() {
  if (config.jwtSecret.length < 32) throw new Error('JWT_SECRET precisa ter pelo menos 32 caracteres');
}
