import { SqliteStore } from './sqlite-store.js';
import { buildApp } from './app.js';
import { LocalStore } from './store.js';

const mode = process.env.APP_MODE ?? 'self-hosted';
if (mode !== 'self-hosted' && mode !== 'local') throw new Error('APP_MODE must be self-hosted or local');
if (process.env.NODE_ENV === 'production' && mode === 'local') throw new Error('Local guest authentication must not run in production');
const legacyLocalPath = process.env.LOCAL_DATA_PATH ?? '.data/riffrush.json';
const store = mode === 'self-hosted'
  ? new SqliteStore(process.env.SQLITE_PATH ?? '/data/riffrush.sqlite')
  : new LocalStore(process.env.SQLITE_PATH ?? legacyLocalPath, process.env.SQLITE_PATH ? legacyLocalPath : undefined);
if (store instanceof LocalStore) await store.load();
const { app } = await buildApp({ mode,
  onAdminSetup: token => console.info('RiffRush 后台首次设置（仅管理员使用） /admin/#setup=' + token),
  localSecret: process.env.LOCAL_AUTH_SECRET, origins: process.env.ALLOWED_ORIGINS?.split(',') }, store);
app.addHook('onClose', async () => store.db.close());
await app.listen({ port: Number(process.env.PORT ?? 8080), host: mode === 'local' ? '127.0.0.1' : process.env.HOST ?? '127.0.0.1' });
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => void app.close());
