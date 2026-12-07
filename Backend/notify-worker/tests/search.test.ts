import { test } from 'node:test';
import assert from 'node:assert/strict';
import { interpretQuery, sanitizeInterpretation, normalizeQuery } from '../src/search.ts';

function environment(groq = true) {
 const store = new Map<string, string>();
 const env = {
  GROQ_API_KEY: groq ? 'test-only-key' : undefined,
  NOTIFY: {
   get: async (key: string) => store.get(key) ?? null,
   put: async (key: string, value: string) => { store.set(key, value); },
  },
 } as any;
 return { env, store };
}

function groqUpstream(content: unknown, onCall?: () => void) {
 return (async () => {
  onCall?.();
  return Response.json({ choices: [{ message: { content: JSON.stringify(content) } }] });
 }) as unknown as typeof fetch;
}

test('sanitize keeps allowed tags and drops generic or malformed keywords', () => {
 const clean = sanitizeInterpretation({ tags: ['Arts & Crafts', 'Made Up'], keywords: ['Knitting', 'new', 'ab', 7, 'painting', 'knitting'] });
 assert.deepEqual(clean, { tags: ['Arts & Crafts'], keywords: ['knitting', 'painting'] });
});

test('normalizeQuery collapses case and spacing so equivalent searches share a cache entry', () => {
 assert.equal(normalizeQuery('  Something   to do with my HANDS '), 'something to do with my hands');
});

test('interprets once, then serves every student from cache', async () => {
 const { env } = environment();
 let calls = 0;
 const upstream = groqUpstream({ tags: ['Arts & Crafts'], keywords: ['knitting'] }, () => { calls++; });
 assert.deepEqual(await interpretQuery(env, 'hands', upstream), { tags: ['Arts & Crafts'], keywords: ['knitting'] });
 assert.deepEqual(await interpretQuery(env, 'HANDS ', upstream), { tags: ['Arts & Crafts'], keywords: ['knitting'] });
 assert.equal(calls, 1);
});

test('a Groq failure returns null and caches nothing', async () => {
 const { env, store } = environment();
 const failing = (async () => new Response('slow down', { status: 429 })) as unknown as typeof fetch;
 assert.equal(await interpretQuery(env, 'puppies', failing), null);
 assert.equal(store.size, 0);
});

test('missing Groq key returns null without calling upstream', async () => {
 const { env } = environment(false);
 assert.equal(await interpretQuery(env, 'puppies', (async () => { throw new Error('should not call'); }) as unknown as typeof fetch), null);
});
