import { buildApp } from './app.js';
import { assertProdConfig, config } from './config.js';
import { migrate } from './migrate.js';
import { pool } from './db.js';

assertProdConfig();
await migrate(); // aplica migrations pendentes na subida (com advisory lock, seguro com várias réplicas)
const app = await buildApp();

const stop = async () => { await app.close(); await pool.end(); process.exit(0); };
process.on('SIGTERM', stop);
process.on('SIGINT', stop);

await app.listen({ port: config.port, host: '0.0.0.0' });
