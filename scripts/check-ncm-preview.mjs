// Isolated research only: npm install the pinned community package in NCM_RUNTIME.
// No user login, paid-song unlocking, alternate providers, or production game writes.
import { createRequire } from 'node:module';
import { mkdir, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { resolve, join } from 'node:path';

const output = resolve(process.env.NCM_OUTPUT ?? 'ncm-evidence');
await mkdir(output, { recursive: true });
await mkdir(tmpdir(), { recursive: true });
process.env.NETEASE_COOKIE = '';
process.env.ENABLE_GENERAL_UNBLOCK = 'false';
process.env.ENABLE_RANDOM_CN_IP = 'false';
process.env.ENABLE_PROXY = 'false';
const require = createRequire(join(resolve(process.env.NCM_RUNTIME), 'package.json'));
const root = resolve(require.resolve('@neteasecloudmusicapienhanced/api/package.json'), '..');
const version = require(join(root, 'package.json')).version;
const candidateLimit = Number(process.env.NCM_CANDIDATE_LIMIT ?? 30);
await writeFile(join(tmpdir(), 'anonymous_token'), '', { mode: 0o600 });
const api = require(root);
// Keep upstream debug logs (which may contain tokens or URLs) out of the evidence.
const report = { date: new Date().toISOString(), version, userLogin: false, unblock: false, candidateLimit, rounds: [] };
const log = message => process.stdout.write(JSON.stringify(message) + '\n');
console.log = console.info = console.error = () => {};
const { getXeapiPublicKey } = require(join(root, 'util/xeapiKey'));
const { cookieToJson, generateDeviceId } = require(join(root, 'util/index'));
require('axios').default.defaults.timeout = 20000;

let stage = 'initialize';
try {
  // Fresh anonymous client state, following the community SDK's key/token flow.
  global.deviceId = generateDeviceId();
  const key = await getXeapiPublicKey({}, global.deviceId);
  await writeFile(join(tmpdir(), 'xeapi_public_key'), JSON.stringify(key), { mode: 0o600 });
  const guest = await api.register_anonimous({ cookie: {}, timeout: 20000, randomCNIP: false });
  const cookie = cookieToJson(guest.body.cookie ?? '');
  if (guest.body.code !== 200 || !cookie.MUSIC_A || cookie.MUSIC_U) {
    throw new Error(`anonymous initialization failed: ${guest.body.code}`);
  }
  report.anonymousInitialized = true;
  const options = { cookie, timeout: 20000, randomCNIP: false, unblock: 'false' };
  const manifests = [];
  for (let round = 1; round <= Number(process.env.NCM_ROUNDS ?? 3); round++) {
    for (const name of (process.env.NCM_ARTISTS ?? '周杰伦,陈奕迅,五月天').split(',')) {
      const row = { round, name, songs: [] };
      report.rounds.push(row);
      stage = `search:${round}:${name}`;
      let start = performance.now();
      const search = await api.search({ ...options, keywords: name, type: 100, limit: 20 });
      row.searchMs = Math.round(performance.now() - start);
      const artist = search.body.result?.artists?.find(a => a.name === name);
      if (!artist) {
        row.failure = `artist missing: ${search.body.code}`;
        log(row);
        continue;
      }
      row.artistId = artist.id;
      stage = `songs:${round}:${name}`;
      start = performance.now();
      const songs = await api.artist_songs({ ...options, id: artist.id, limit: candidateLimit, order: 'hot' });
      row.songsMs = Math.round(performance.now() - start);
      const seen = new Set();
      const candidates = (songs.body.songs ?? []).filter(song => {
        const title = song.name.normalize('NFKC').replace(/\([^)]*\)|\[[^\]]*\]/g, '').replace(/\s+/g, '').toLowerCase();
        if (seen.has(title)) return false;
        seen.add(title);
        return true;
      });
      row.candidateCount = candidates.length;
      if (!candidates.length) {
        row.failure = `songs missing: ${songs.body.code}`;
        log(row);
        continue;
      }
      stage = `urls:${round}:${name}`;
      start = performance.now();
      const response = await api.song_url_v1({ ...options, id: candidates.map(s => s.id).join(','), level: 'standard' });
      row.urlsMs = Math.round(performance.now() - start);
      const urls = new Map((response.body.data ?? []).map(s => [s.id, s]));
      const playable = [];
      for (const song of candidates) {
        const resource = urls.get(song.id);
        const detail = {
          id: song.id, title: song.name, artists: (song.ar ?? []).map(a => a.name),
          code: resource?.code, hasUrl: !!resource?.url, durationMs: resource?.time,
          bytes: resource?.size, type: resource?.type, trial: resource?.freeTrialInfo,
        };
        row.songs.push(detail);
        if (resource?.url) playable.push({ ...detail, url: resource.url });
      }
      row.urlCount = playable.length;
      row.tenAvailable = playable.length >= 10;
      if (row.tenAvailable) manifests.push({ round, name, tracks: playable.slice(0, 10) });
      log({ round, name, searchMs: row.searchMs, candidateCount: row.candidateCount, urlCount: row.urlCount, tenAvailable: row.tenAvailable });
    }
  }
  // Temporary signed URLs are for the native probe only, never committed or logged.
  await writeFile(join(output, 'manifest.private.json'), JSON.stringify({ sessions: manifests }), { mode: 0o600 });
  report.sessionsWithTenUrls = manifests.length;
} catch (error) {
  report.failure = { stage, message: error?.body?.message ?? error?.message ?? `code ${error?.body?.code}` };
  log(report.failure);
  process.exitCode = 1;
} finally {
  await writeFile(join(output, 'results.json'), JSON.stringify(report, null, 2));
  log({ result: join(output, 'results.json'), sessionsWithTenUrls: report.sessionsWithTenUrls ?? 0 });
}
