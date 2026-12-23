import { randomBytes, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import type { DatabaseSync } from 'node:sqlite';
import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { GameError } from './game.js';

const derive = promisify(scrypt);
const lifetime = 8 * 3600;
const newPassword = z.string().min(10, '请至少输入 10 个字符').max(128);
const password = z.string().min(1).max(128);
const tokenOf = (req: FastifyRequest) => req.headers.cookie?.match(/(?:^|;\s*)rr_admin=([\w-]+)/)?.[1] ?? '';

export function adminAuth(app: FastifyInstance, db: DatabaseSync, onSetup?: (token: string) => void) {
  db.exec(
    'CREATE TABLE IF NOT EXISTS admin_account(id INTEGER PRIMARY KEY CHECK(id=1), salt TEXT NOT NULL, hash TEXT NOT NULL)',
  );
  const account = () =>
    db.prepare('SELECT salt,hash FROM admin_account WHERE id=1').get() as { salt: string; hash: string } | undefined;
  let setupToken = '';
  if (!account()) {
    setupToken = randomBytes(24).toString('base64url');
    onSetup?.(setupToken);
  }
  const sessions = new Map<string, number>();
  const signedIn = (req: FastifyRequest) => (sessions.get(tokenOf(req)) ?? 0) > Date.now();
  function requireAdmin(req: FastifyRequest) {
    if (!signedIn(req)) throw new GameError('请登录管理后台', 401);
  }
  function cookie(req: FastifyRequest, value: string, age: number) {
    const https = req.protocol === 'https' || req.headers['x-forwarded-proto'] === 'https';
    // Use the browser's default directory path so reverse proxies can retain their /api prefix.
    return 'rr_admin=' + value + '; HttpOnly; SameSite=Strict; Max-Age=' + age + (https ? '; Secure' : '');
  }
  function startSession(req: FastifyRequest, reply: FastifyReply) {
    for (const [key, expires] of sessions) if (expires <= Date.now()) sessions.delete(key);
    const token = randomBytes(32).toString('base64url');
    sessions.set(token, Date.now() + lifetime * 1000);
    reply.header('Set-Cookie', cookie(req, token, lifetime));
    return { authenticated: true };
  }
  async function matches(value: string, saved: { salt: string; hash: string }) {
    return timingSafeEqual((await derive(value, saved.salt, 64)) as Buffer, Buffer.from(saved.hash, 'hex'));
  }
  async function passwordRecord(value: string) {
    const salt = randomBytes(16).toString('hex');
    return [salt, ((await derive(value, salt, 64)) as Buffer).toString('hex')] as const;
  }

  app.get('/session', async (req) => ({ authenticated: signedIn(req), setup: !account() }));
  app.post('/setup', async (req, reply) => {
    const body = z.object({ token: z.string(), password: newPassword }).parse(req.body);
    if (!setupToken || body.token !== setupToken) throw new GameError('请使用服务启动日志中的首次设置链接', 403);
    const result = db
      .prepare('INSERT OR IGNORE INTO admin_account VALUES(1,?,?)')
      .run(...(await passwordRecord(body.password)));
    setupToken = '';
    if (!result.changes) throw new GameError('管理员密码已设置，请直接登录', 409);
    return startSession(req, reply);
  });
  let attempts = 0,
    windowEnd = 0;
  app.post('/login', async (req, reply) => {
    const body = z.object({ password }).parse(req.body);
    if (Date.now() >= windowEnd) {
      attempts = 0;
      windowEnd = Date.now() + 60000;
    }
    if (++attempts > 12) throw new GameError('尝试次数过多，请一分钟后再登录', 429);
    const saved = account();
    if (!saved || !(await matches(body.password, saved))) throw new GameError('密码不正确，请重新输入', 401);
    attempts = 0;
    return startSession(req, reply);
  });
  app.post('/logout', async (req, reply) => {
    sessions.delete(tokenOf(req));
    return reply.header('Set-Cookie', cookie(req, '', 0)).send({ authenticated: false });
  });
  app.post('/password', async (req, reply) => {
    requireAdmin(req);
    const body = z.object({ current: password, password: newPassword }).parse(req.body);
    const saved = account()!;
    if (!(await matches(body.current, saved))) throw new GameError('当前密码不正确', 400);
    const record = await passwordRecord(body.password);
    const changed = db
      .prepare('UPDATE admin_account SET salt=?,hash=? WHERE id=1 AND hash=?')
      .run(...record, saved.hash);
    if (!changed.changes) throw new GameError('密码已经更改，请重新登录', 409);
    sessions.clear();
    return startSession(req, reply);
  });
  return requireAdmin;
}
