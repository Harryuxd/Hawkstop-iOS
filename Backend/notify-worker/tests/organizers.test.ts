import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { hashCode, organizerPoster, organizers, parsePost } from '../src/organizers.ts';

const NOW = Date.parse('2026-12-04T20:00:00Z');
const ARTS = 'arts-council-waterloo';
const LOCUS = 'locus-house-council-waterloo';
const CODES: Record<string, string> = { [ARTS]: 'arts-7kq4-m9tx', [LOCUS]: 'locus-2hd8-pw3v' };

async function environment() {
 const db = new DatabaseSync(':memory:');
 db.exec(readFileSync(new URL('../migrations/0003_organizer_posts.sql', import.meta.url), 'utf8'));
 for (const [id, code] of Object.entries(CODES)) db.prepare('INSERT INTO organizer_access VALUES (?, ?, ?)').run(id, await hashCode(code), NOW);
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
 const kv = new Map<string, { value: any; metadata?: unknown }>();
 return {
  SAVES: { prepare },
  NOTIFY: {
   get: async (key: string) => kv.get(key)?.value ?? null,
   put: async (key: string, value: any, options?: { metadata?: unknown }) => { kv.set(key, { value, metadata: options?.metadata }); },
   getWithMetadata: async (key: string) => ({ value: kv.get(key)?.value ?? null, metadata: kv.get(key)?.metadata ?? null }),
  },
 } as any;
}

function pusher(devices: { token: string; follows: string[] }[]) {
 const sent: { token: string; alert: any }[] = [];
 return { sent, configured: true, devices: async () => devices, send: async (device: any, alert: any) => { sent.push({ token: device.token, alert }); return 200; }, remove: async () => {} };
}

const DRAFT_ID = '6F1C2B9A-0D4E-4C1F-9E2B-7A8D3C5B1E20';
const post = (draft: Record<string, unknown> = {}, overrides: Record<string, unknown> = {}) => ({
 id: DRAFT_ID.toLowerCase(), branches: ['residence', 'locus'], startsAt: '2026-12-10T23:00:00Z', endsAt: '2026-12-11T01:00:00Z',
 posterURL: 'https://api.wluhawkstop.ca/v1/organizers/posters/abc',
 draft: { id: DRAFT_ID, title: 'Paint Night', organizerID: ARTS, organizerName: 'Arts Council', start: 787014000, coHosts: [], ...draft },
 ...overrides,
});

const call = (env: any, method: string, path: string, options: { as?: string | null; code?: string; body?: unknown; raw?: BodyInit; type?: string } = {}, push = pusher([])) => {
 const headers: Record<string, string> = {};
 if (options.as !== null) {
  const id = options.as ?? ARTS;
  headers['X-Organizer-ID'] = id;
  headers['X-Organizer-Code'] = options.code ?? CODES[id] ?? '';
 }
 if (options.type) headers['Content-Type'] = options.type;
 const body = options.raw ?? (options.body === undefined ? undefined : JSON.stringify(options.body));
 return organizers(new Request(`https://example.org${path}`, { method, headers, body }), env, push as any, NOW);
};
const list = async (env: any) => ((await (await call(env, 'GET', '/v1/organizers/posts', { as: null })).json()) as any).posts;

test('each organization posts only with its own code', async () => {
 const env = await environment();
 assert.equal((await call(env, 'POST', '/v1/organizers/verify', { as: null })).status, 401);
 assert.equal((await call(env, 'POST', '/v1/organizers/verify', { code: CODES[LOCUS] })).status, 401);
 assert.equal((await call(env, 'POST', '/v1/organizers/verify', { as: 'unknown-council', code: 'anything' })).status, 401);
 const ok = await call(env, 'POST', '/v1/organizers/verify');
 assert.deepEqual(await ok.json(), { ok: true, organizerID: ARTS });
 assert.equal((await call(env, 'POST', '/v1/organizers/posts', { as: LOCUS, body: { post: post() } })).status, 403);
});

test('repeated wrong codes are throttled', async () => {
 const env = await environment();
 for (let attempt = 0; attempt < 10; attempt++) assert.equal((await call(env, 'POST', '/v1/organizers/verify', { code: 'guess' + attempt })).status, 401);
 assert.equal((await call(env, 'POST', '/v1/organizers/verify')).status, 429);
});

test('posts publish, list, and notify followers of every host and branch once', async () => {
 const env = await environment();
 const push = pusher([
  { token: 'arts-fan', follows: [ARTS] }, { token: 'locus-fan', follows: [LOCUS] },
  { token: 'branch-fan', follows: ['campus-branch-locus'] }, { token: 'other', follows: ['some-club'] },
 ]);
 const created = await call(env, 'POST', '/v1/organizers/posts', { body: { post: post({ coHosts: [{ id: LOCUS, name: 'LOCUS House Council' }] }), notify: true } }, push);
 assert.equal(created.status, 200);
 const body = await created.json() as any;
 assert.equal(body.notified, 3);
 assert.deepEqual(push.sent.map((item) => item.token).sort(), ['arts-fan', 'branch-fan', 'locus-fan']);
 assert.equal(push.sent[0].alert.eventID, `created-${DRAFT_ID}`);
 assert.equal(body.post.createdAt, '2026-12-04T20:00:00Z');
 const posts = await list(env);
 assert.equal(posts.length, 1);
 assert.equal(posts[0].draft.coHosts[0].id, LOCUS);

 const edited = await call(env, 'POST', '/v1/organizers/posts', { body: { post: post({ title: 'Paint & Sip Night' }), notify: true } }, push);
 assert.equal((await edited.json() as any).notified, 0);
 assert.equal((await list(env))[0].draft.title, 'Paint & Sip Night');
});

test('only the lead host edits or deletes; a co-host can take itself off', async () => {
 const env = await environment();
 await call(env, 'POST', '/v1/organizers/posts', { body: { post: post({ coHosts: [{ id: LOCUS, name: 'LOCUS House Council' }] }) } });
 const id = DRAFT_ID.toLowerCase();
 assert.equal((await call(env, 'POST', '/v1/organizers/posts', { as: LOCUS, body: { post: post({ organizerID: LOCUS, organizerName: 'LOCUS House Council', coHosts: [] }) } })).status, 403);

 const left = await call(env, 'DELETE', `/v1/organizers/posts/${id}`, { as: LOCUS });
 assert.equal(left.status, 200);
 assert.equal((await left.json() as any).removed, 'coHost');
 assert.deepEqual((await list(env))[0].draft.coHosts, []);
 assert.equal((await call(env, 'DELETE', `/v1/organizers/posts/${id}`, { as: LOCUS })).status, 403);

 assert.equal((await call(env, 'DELETE', `/v1/organizers/posts/${id}`)).status, 200);
 assert.deepEqual(await list(env), []);
 assert.equal((await call(env, 'POST', '/v1/organizers/posts', { body: { post: post() } })).status, 404);
});

test('posters upload with a code and load without one', async () => {
 const env = await environment();
 const bytes = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3]);
 assert.equal((await call(env, 'POST', '/v1/organizers/posters', { raw: bytes, type: 'text/html' })).status, 400);
 assert.equal((await call(env, 'POST', '/v1/organizers/posters', { as: null, raw: bytes, type: 'image/jpeg' })).status, 401);
 const uploaded = await call(env, 'POST', '/v1/organizers/posters', { raw: bytes, type: 'image/jpeg' });
 const { url } = await uploaded.json() as any;
 assert.match(url, /^https:\/\/example\.org\/v1\/organizers\/posters\/[0-9a-f-]{36}$/);
 const served = await organizerPoster(new Request(url), env);
 assert.equal(served?.headers.get('Content-Type'), 'image/jpeg');
 assert.deepEqual(new Uint8Array(await served!.arrayBuffer()), bytes);
 assert.equal((await organizerPoster(new Request('https://example.org/v1/organizers/posters/nope'), env))?.status, 404);
 assert.equal(await organizerPoster(new Request('https://example.org/v1/organizers/posts'), env), null);
});

test('parsePost rejects posts the apps could not show', () => {
 assert.equal(parsePost(post({ title: '' }), NOW), 'invalid title');
 assert.equal(parsePost(post({}, { id: 'different-id-1234' }), NOW), 'invalid id');
 assert.equal(parsePost(post({}, { branches: ['studentsUnion'] }), NOW), 'invalid branches');
 assert.equal(parsePost(post({ coHosts: [{ id: ARTS, name: 'Arts Council' }] }), NOW), 'invalid coHosts');
 assert.equal(parsePost(post({ coHosts: Array.from({ length: 6 }, (_, index) => ({ id: `club-${index}`, name: 'Club' })) }), NOW), 'invalid coHosts');
 assert.equal(parsePost(post({}, { posterURL: 'http://example.org/a.jpg' }), NOW), 'invalid posterURL');
 assert.equal(parsePost(post({}, { startsAt: '2030-01-01T00:00:00Z' }), NOW), 'invalid startsAt');
 assert.equal(parsePost(post({ description: 'x'.repeat(41_000) }), NOW), 'draft too large');
 const parsed = parsePost(post(), NOW) as any;
 assert.deepEqual(parsed.branches, ['residence', 'locus']);
 assert.equal(parsed.draft.organizerID, ARTS);
});
