import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { athletics, parsePost } from '../src/athletics.ts';

const CODE = 'golden-hawks-staff-2026';
const NOW = Date.parse('2026-12-04T20:00:00Z');

function environment(code: string | null = CODE) {
 const db = new DatabaseSync(':memory:');
 db.exec(readFileSync(new URL('../migrations/0002_athletics_posts.sql', import.meta.url), 'utf8'));
 const prepare = (sql: string) => {
  let params: any[] = [];
  const statement = {
   bind: (...values: any[]) => { params = values; return statement; },
   run: async () => db.prepare(sql).run(...params),
   first: async () => db.prepare(sql).get(...params) ?? null,
   all: async () => ({ results: db.prepare(sql).all(...params) }),
  };
  return statement;
 };
 const kv = new Map<string, string>();
 return { SAVES: { prepare }, ATHLETICS_CODE: code ?? undefined, NOTIFY: { get: async (key: string) => kv.get(key) ?? null, put: async (key: string, value: string) => { kv.set(key, value); } } } as any;
}

function pusher(devices: { token: string; follows: string[] }[], statuses: Record<string, number> = {}) {
 const sent: { token: string; alert: any }[] = [];
 const removed: string[] = [];
 return {
  sent, removed,
  configured: true,
  devices: async () => devices,
  send: async (device: any, alert: any) => { sent.push({ token: device.token, alert }); return statuses[device.token] ?? 200; },
  remove: async (device: any) => { removed.push(device.token); },
 };
}

const post = (overrides: Record<string, unknown> = {}) => ({
 teamID: 'laurier-brantford-athletics-mbball', teamName: 'Laurier Brantford Men\'s Basketball', sport: 'Men\'s Basketball', campus: 'Brantford',
 title: 'Tournament at Humber', startsAt: '2026-12-06T14:00:00Z', endsAt: '2026-12-06T22:00:00Z', venue: 'Humber Athletics Centre', city: 'Etobicoke',
 notes: 'Free admission. Park in Lot 3.', linkedEventID: 'laurier-brantford-athletics-4521',
 games: [
  { startsAt: '2026-12-06T18:00:00Z', opponent: 'Sheridan', location: 'Court 2' },
  { startsAt: '2026-12-06T14:00:00Z', opponent: 'Humber', location: 'Court 1' },
 ],
 ...overrides,
});

const call = (env: any, method: string, path: string, options: { code?: string | null; body?: unknown } = {}, push = pusher([])) => {
 const headers: Record<string, string> = {};
 if (options.code !== null) headers['X-Athletics-Code'] = options.code ?? CODE;
 return athletics(new Request(`https://example.org${path}`, { method, headers, body: options.body === undefined ? undefined : JSON.stringify(options.body) }), env, push as any, NOW);
};
const list = async (env: any) => ((await (await call(env, 'GET', '/v1/athletics/posts', { code: null })).json()) as any).posts;

test('staff endpoints need the configured code', async () => {
 const env = environment();
 assert.equal((await call(env, 'POST', '/v1/athletics/verify', { code: null })).status, 401);
 assert.equal((await call(env, 'POST', '/v1/athletics/verify', { code: 'wrong' })).status, 401);
 assert.equal((await call(env, 'POST', '/v1/athletics/posts', { code: 'wrong', body: { post: post() } })).status, 401);
 assert.equal((await call(env, 'DELETE', '/v1/athletics/posts/abcdefgh-1234', { code: '' })).status, 401);
 const ok = await call(env, 'POST', '/v1/athletics/verify');
 assert.equal(ok.status, 200);
 assert.deepEqual(await ok.json(), { ok: true });
 assert.equal((await call(env, 'GET', '/v1/athletics/posts', { code: null })).status, 200);
});

test('an unset staff secret disables every staff endpoint', async () => {
 const env = environment(null);
 assert.equal((await call(env, 'POST', '/v1/athletics/verify')).status, 503);
 assert.equal((await call(env, 'POST', '/v1/athletics/posts', { body: { post: post() } })).status, 503);
 assert.equal((await call(env, 'DELETE', '/v1/athletics/posts/abcdefgh-1234')).status, 503);
});

test('repeated wrong codes are throttled', async () => {
 const env = environment();
 for (let attempt = 0; attempt < 10; attempt++) assert.equal((await call(env, 'POST', '/v1/athletics/verify', { code: 'guess' + attempt })).status, 401);
 assert.equal((await call(env, 'POST', '/v1/athletics/verify')).status, 429);
});

test('validation rejects malformed posts', () => {
 const bad: [string, Record<string, unknown>][] = [
  ['invalid teamID', { teamID: 'Laurier Basketball' }],
  ['invalid title', { title: '   ' }],
  ['invalid title', { title: 'x'.repeat(121) }],
  ['invalid venue', { venue: '' }],
  ['invalid campus', { campus: 'Milton' }],
  ['invalid startsAt', { startsAt: 'Saturday' }],
  ['invalid startsAt', { startsAt: '2031-01-01T00:00:00Z' }],
  ['invalid endsAt', { endsAt: '2026-12-05T00:00:00Z' }],
  ['invalid notes', { notes: 'x'.repeat(2001) }],
  ['invalid linkedEventID', { linkedEventID: 'bad id!' }],
  ['invalid games', { games: Array.from({ length: 25 }, () => ({ startsAt: '2026-12-06T14:00:00Z', opponent: 'Humber' })) }],
  ['invalid game opponent', { games: [{ startsAt: '2026-12-06T14:00:00Z', opponent: '' }] }],
  ['invalid game time', { games: [{ startsAt: '2027-03-01T14:00:00Z', opponent: 'Humber' }] }],
  ['invalid game score', { games: [{ startsAt: '2026-12-06T14:00:00Z', opponent: 'Humber', teamScore: 'ten', opponentScore: '3' }] }],
  ['invalid game score', { games: [{ startsAt: '2026-12-06T14:00:00Z', opponent: 'Humber', teamScore: '3' }] }],
  ['invalid id', { id: 'NOT VALID' }],
 ];
 for (const [message, overrides] of bad) assert.equal(parsePost(post(overrides), NOW), message, JSON.stringify(overrides));
 assert.equal(parsePost(null, NOW), 'missing post');
 const cleaned = parsePost(post({ city: '  ', games: [{ startsAt: '2026-12-06T14:00:00.000Z', opponent: ' Humber ', teamScore: 3, opponentScore: '1' }] }), NOW) as any;
 assert.equal(cleaned.city, undefined);
 assert.deepEqual(cleaned.games, [{ startsAt: '2026-12-06T14:00:00Z', opponent: 'Humber', teamScore: '3', opponentScore: '1' }]);
});

test('posts are created, edited with results, and soft deleted', async () => {
 const env = environment();
 const created = await call(env, 'POST', '/v1/athletics/posts', { body: { post: post({ id: undefined, createdAt: 'ignored' }) } });
 assert.equal(created.status, 200);
 const { post: saved, notified } = await created.json() as any;
 assert.equal(notified, 0);
 assert.match(saved.id, /^[0-9a-f-]{36}$/);
 assert.equal(saved.createdAt, '2026-12-04T20:00:00Z');
 assert.deepEqual(saved.games.map((game: any) => game.opponent), ['Humber', 'Sheridan']);
 assert.equal((await list(env)).length, 1);

 const games = saved.games.map((game: any, index: number) => ({ ...game, teamScore: String(70 + index), opponentScore: '64' }));
 const edited = await call(env, 'POST', '/v1/athletics/posts', { body: { post: { ...saved, games, notes: undefined } } });
 assert.equal(edited.status, 200);
 const [stored] = await list(env);
 assert.equal(stored.id, saved.id);
 assert.equal(stored.createdAt, saved.createdAt);
 assert.equal(stored.notes, undefined);
 assert.equal(stored.games[1].teamScore, '71');

 assert.equal((await call(env, 'POST', '/v1/athletics/posts', { body: { post: post({ id: 'abcdefgh-0000' }) } })).status, 404);
 assert.equal((await call(env, 'DELETE', `/v1/athletics/posts/${saved.id}`)).status, 200);
 assert.deepEqual(await list(env), []);
 assert.equal((await call(env, 'DELETE', `/v1/athletics/posts/${saved.id}`)).status, 404);
 assert.equal((await call(env, 'POST', '/v1/athletics/posts', { body: { post: saved } })).status, 404);
});

test('the list skips deleted posts and game days more than 60 days old', async () => {
 const env = environment();
 const save = async (startsAt: string) => (await (await call(env, 'POST', '/v1/athletics/posts', { body: { post: post({ startsAt, endsAt: undefined, games: [] }) } })).json() as any).post;
 await save('2026-09-01T14:00:00Z');
 const recent = await save('2026-11-01T14:00:00Z');
 const upcoming = await save('2027-01-10T14:00:00Z');
 const removed = await save('2027-01-11T14:00:00Z');
 await call(env, 'DELETE', `/v1/athletics/posts/${removed.id}`);
 assert.deepEqual((await list(env)).map((item: any) => item.id), [recent.id, upcoming.id]);
});

test('notify pushes only to followers of the team and drops dead tokens', async () => {
 const env = environment();
 const push = pusher([
  { token: 'a', follows: ['laurier-brantford-athletics-mbball', 'rubric-club-1'] },
  { token: 'b', follows: ['laurier-athletics-mbball'] },
  { token: 'c', follows: [] },
  { token: 'd', follows: ['laurier-brantford-athletics-mbball'] },
 ], { d: 410 });
 const response = await call(env, 'POST', '/v1/athletics/posts', { body: { post: post(), notify: true } }, push);
 const { post: saved, notified } = await response.json() as any;
 assert.equal(notified, 1);
 assert.deepEqual(push.sent.map((item) => item.token), ['a', 'd']);
 assert.deepEqual(push.removed, ['d']);
 assert.equal(push.sent[0].alert.title, 'Laurier Brantford Men\'s Basketball');
 assert.match(push.sent[0].alert.body, /^Tournament at Humber · Sun, Dec\.? 6/);
 assert.equal(push.sent[0].alert.eventID, 'laurier-brantford-athletics-4521');

 const quiet = pusher([{ token: 'a', follows: ['laurier-brantford-athletics-mbball'] }]);
 await call(env, 'POST', '/v1/athletics/posts', { body: { post: { ...saved, linkedEventID: undefined }, notify: false } }, quiet);
 assert.equal(quiet.sent.length, 0);
 const update = pusher([{ token: 'a', follows: ['laurier-brantford-athletics-mbball'] }]);
 await call(env, 'POST', '/v1/athletics/posts', { body: { post: { ...saved, linkedEventID: undefined }, notify: true } }, update);
 assert.equal(update.sent[0].alert.eventID, `athletics-post-${saved.id}`);
 assert.match(update.sent[0].alert.body, /^Updated: /);
});
