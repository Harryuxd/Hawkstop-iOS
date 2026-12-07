import { test } from 'node:test';
import assert from 'node:assert/strict';
import { resolveBucketMatches, sanitizeMatches, bucketHash, readMatches } from '../src/bucket.ts';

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

function groqUpstream(byIndex: Record<number, unknown[]>, onCall?: () => void) {
 return (async () => {
  onCall?.();
  const results = Object.entries(byIndex).map(([i, items]) => ({ i: Number(i), items }));
  return Response.json({ choices: [{ message: { content: JSON.stringify({ results }) } }] });
 }) as unknown as typeof fetch;
}

const items = [{ id: 5, title: 'Cheer at Homecoming football' }, { id: 9, title: 'Join your first Laurier club' }];
const homecoming = { id: 'athletics-1', title: 'Football: Laurier vs Western (Homecoming)', description: 'Home game.' };
const trivia = { id: 'rubric-2', title: 'Exam Trivia', description: 'Kahoot with snacks.' };

test('sanitizeMatches keeps only sent ids, drops duplicates, and caps at two', () => {
 const allowed = new Set([1, 2, 3]);
 assert.deepEqual(sanitizeMatches([3, '1', 99, 3, 2], allowed), [3, 1]);
 assert.deepEqual(sanitizeMatches('nope', allowed), []);
});

test('bucketHash ignores item order', () => {
 assert.equal(bucketHash(items), bucketHash([...items].reverse()));
 assert.notEqual(bucketHash(items), bucketHash([items[0]]));
});

test('matches misses, caches every result including no-match, and serves cache on repeat', async () => {
 const { env } = environment();
 let calls = 0;
 const first = await resolveBucketMatches(env, items, [homecoming, trivia], 44, groqUpstream({ 0: [5, 777] }, () => { calls++; }));
 assert.deepEqual(first.matches, { 'athletics-1': [5], 'rubric-2': [] }); // invented id dropped; omitted event = no match
 assert.equal(first.matchedCount, 2);

 const second = await resolveBucketMatches(env, items, [homecoming, trivia], 44, groqUpstream({}, () => { calls++; }));
 assert.equal(second.matchedCount, 0);
 assert.deepEqual(second.matches['athletics-1'], [5]);
 assert.equal(calls, 1);
});

test('an edited bucket list re-matches cached events', async () => {
 const { env } = environment();
 await resolveBucketMatches(env, items, [homecoming], 44, groqUpstream({ 0: [5] }));
 let calls = 0;
 const edited = [...items, { id: 38, title: 'Watch Golden Hawks basketball' }];
 const result = await resolveBucketMatches(env, edited, [homecoming], 44, groqUpstream({ 0: [5] }, () => { calls++; }));
 assert.equal(calls, 1);
 assert.equal((await readMatches(env))['athletics-1'].b, bucketHash(edited));
 assert.deepEqual(result.matches['athletics-1'], [5]);
});

test('a rate limit stops further batches and leaves the rest pending', async () => {
 const { env } = environment();
 const events = Array.from({ length: 30 }, (_, i) => ({ id: `e${i}`, title: `Event ${i}` }));
 let calls = 0;
 const limited = (async () => { calls++; return new Response('slow down', { status: 429 }); }) as unknown as typeof fetch;
 const result = await resolveBucketMatches(env, items, events, 44, limited);
 assert.equal(calls, 1); // the second batch is never attempted
 assert.deepEqual(result.matches, {});
});

test('missing Groq key returns cached only and never calls upstream', async () => {
 const { env } = environment(false);
 const result = await resolveBucketMatches(env, items, [homecoming], 44,
  (async () => { throw new Error('should not call'); }) as unknown as typeof fetch);
 assert.deepEqual(result.matches, {});
});
