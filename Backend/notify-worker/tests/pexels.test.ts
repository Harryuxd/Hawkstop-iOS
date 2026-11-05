import { test } from 'node:test';
import assert from 'node:assert/strict';
import { pexelsCovers } from '../src/pexels.ts';

const providerPhoto = { id: 42, photographer: 'Campus Photographer', photographer_url: 'https://www.pexels.com/@campus', url: 'https://www.pexels.com/photo/campus-42/', alt: 'Friends on campus', src: { medium: 'https://images.pexels.com/photos/42/photo.jpg?w=350', large2x: 'https://images.pexels.com/photos/42/photo.jpg?w=1600' } };
function environment() {
 const cache = new Map<string, string>();
 return { PEXELS_API_KEY: 'test-only-provider-key', NOTIFY: { get: async (key: string) => cache.get(key) ?? null, put: async (key: string, value: string) => { cache.set(key, value); } } } as any;
}

test('proxy adds provider credentials, normalizes requests, returns credits and caches results', async () => {
 const env = environment(); let calls = 0;
 const upstream = async (url: any, options: any) => {
  calls++;
  assert.equal(options.headers.Authorization, env.PEXELS_API_KEY);
  assert.equal(url.hostname, 'api.pexels.com');
  assert.equal(url.searchParams.get('query'), 'campus life');
  return Response.json({ photos: [providerPhoto], next_page: 'https://api.pexels.com/v1/search?page=2' });
 };
 const request = new Request('https://example.org/v1/covers/pexels?query=campus%20%20life&page=1');
 const response = await pexelsCovers(request, env, upstream as any);
 const data = await response.json() as any;
 assert.equal(data.photos[0].photographer, providerPhoto.photographer);
 assert.equal(data.photos[0].photoURL, providerPhoto.url);
 assert.equal(data.hasMore, true);
 assert.ok(!JSON.stringify(data).includes(env.PEXELS_API_KEY));
 await pexelsCovers(request, env, upstream as any);
 assert.equal(calls, 1);
});

test('curated route and invalid upstream image hosts', async () => {
 const response = await pexelsCovers(new Request('https://example.org/v1/covers/pexels'), environment(), (async (url: any) => {
  assert.equal(url.pathname, '/v1/curated');
  return Response.json({ photos: [{ ...providerPhoto, src: { ...providerPhoto.src, large2x: 'https://attacker.example/photo.jpg' } }], next_page: null });
 }) as any);
 assert.deepEqual((await response.json() as any).photos, []);
});

test('rejects invalid pagination and handles rate limits without exposing upstream bodies', async () => {
 const env = environment();
 assert.equal((await pexelsCovers(new Request('https://example.org/v1/covers/pexels?page=-1'), env)).status, 400);
 assert.equal((await pexelsCovers(new Request('https://example.org/v1/covers/pexels'), { ...env, PEXELS_API_KEY: undefined })).status, 503);
 const response = await pexelsCovers(new Request('https://example.org/v1/covers/pexels'), env, (async () => new Response('private provider diagnostics', { status: 429 })) as any);
 assert.equal(response.status, 429);
 assert.ok(!(await response.text()).includes('private provider diagnostics'));
});
