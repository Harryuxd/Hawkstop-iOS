import { test } from 'node:test';
import assert from 'node:assert/strict';
import { resolveTags, sanitize, contentHash, readCatalog, CATALOG_KEY } from '../src/tags.ts';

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

// A Groq-shaped response echoing classifications for each event by index.
function groqUpstream(byIndex: Record<number, { categories: string[]; tags: string[] }>, onCall?: () => void) {
 return (async () => {
  onCall?.();
  const results = Object.entries(byIndex).map(([i, value]) => ({ i: Number(i), ...value }));
  return Response.json({ choices: [{ message: { content: JSON.stringify({ results }) } }] });
 }) as unknown as typeof fetch;
}

test('sanitize drops invalid labels, caps counts, and guarantees a category', () => {
 const clean = sanitize({ categories: ['Technology', 'Made Up', 'Music', 'Hobbies'], tags: ['Coding & Tech', 'Nonsense', 'Free Food', 'Networking', 'Live Music'] });
 assert.deepEqual(clean.categories, ['Technology', 'Music']); // capped to 2, invalid removed
 assert.deepEqual(clean.tags, ['Coding & Tech', 'Free Food', 'Networking']); // capped to 3, invalid removed
 assert.deepEqual(sanitize({ categories: [], tags: [] }).categories, ['Campus Life']); // never empty
});

test('resolveTags classifies misses, caches them, and serves cache on repeat', async () => {
 const { env, store } = environment();
 let calls = 0;
 const upstream = groqUpstream({ 0: { categories: ['Technology'], tags: ['Coding & Tech'] } }, () => { calls++; });
 const event = { id: 'rubric-1', title: 'LCS Hack Night', description: 'Bring your laptop and build projects with pizza.' };

 const first = await resolveTags(env, [event], 25, upstream);
 assert.deepEqual(first.resolved['rubric-1'], { categories: ['Technology'], tags: ['Coding & Tech'] });
 assert.equal(first.classifiedCount, 1);

 const catalog = await readCatalog(env);
 assert.equal(catalog['rubric-1'].h, contentHash(event));

 const second = await resolveTags(env, [event], 25, upstream);
 assert.equal(second.classifiedCount, 0); // served from cache, no new Groq call
 assert.equal(calls, 1);
 assert.ok(store.get(CATALOG_KEY));
});

test('a changed description invalidates the cached hash and re-tags exactly once', async () => {
 const { env } = environment();
 const placeholder = { id: 'rubric-2', title: 'Poker Night', description: "See the organizer’s original listing for details." };
 await resolveTags(env, [placeholder], 25, groqUpstream({ 0: { categories: ['Hobbies'], tags: ['Trivia & Games'] } }));

 const full = { ...placeholder, description: 'Tournament with prizes, snacks, and a social mixer afterward.' };
 let calls = 0;
 const result = await resolveTags(env, [full], 25, groqUpstream({ 0: { categories: ['Social'], tags: ['Trivia & Games', 'Free Food'] } }, () => { calls++; }));
 assert.equal(calls, 1); // changed description => reclassified
 assert.deepEqual(result.resolved['rubric-2'].tags, ['Trivia & Games', 'Free Food']);

 const again = await resolveTags(env, [full], 25, groqUpstream({}, () => { throw new Error('should not call'); }));
 assert.equal(again.classifiedCount, 0); // now cached under the new hash
});

test('hallucinated labels from the model are filtered before caching', async () => {
 const { env } = environment();
 const result = await resolveTags(
  env,
  [{ id: 'rubric-3', title: 'Mystery', description: 'A thing.' }],
  25,
  groqUpstream({ 0: { categories: ['Totally Fake'], tags: ['Invented Tag', 'Free Food'] } }),
 );
 assert.deepEqual(result.resolved['rubric-3'], { categories: ['Campus Life'], tags: ['Free Food'] });
});

test('inline limit bounds classification; overflow stays pending for a later pass', async () => {
 const { env } = environment();
 const events = Array.from({ length: 5 }, (_, i) => ({ id: `e${i}`, title: `Event ${i}`, description: 'x' }));
 const byIndex = Object.fromEntries(events.map((_, i) => [i, { categories: ['Campus Life'], tags: [] }]));
 const result = await resolveTags(env, events, 2, groqUpstream(byIndex));
 assert.equal(Object.keys(result.resolved).length, 2); // only 2 classified inline
});

test('Groq transport failure leaves events untagged without throwing', async () => {
 const { env } = environment();
 const failing = (async () => new Response('upstream boom', { status: 500 })) as unknown as typeof fetch;
 const result = await resolveTags(env, [{ id: 'rubric-9', title: 'X', description: 'y' }], 25, failing);
 assert.equal(result.classifiedCount, 0);
 assert.deepEqual(result.resolved, {});
});

test('missing Groq key returns cached only and never calls upstream', async () => {
 const { env } = environment(false);
 const result = await resolveTags(env, [{ id: 'rubric-10', title: 'X', description: 'y' }], 0,
  (async () => { throw new Error('should not call'); }) as unknown as typeof fetch);
 assert.deepEqual(result.resolved, {});
});
