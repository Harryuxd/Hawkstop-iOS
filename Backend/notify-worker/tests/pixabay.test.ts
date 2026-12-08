import { test } from 'node:test';
import assert from 'node:assert/strict';
import { pixabayCovers } from '../src/pixabay.ts';

const hit = { id: 7, pageURL: 'https://pixabay.com/illustrations/christmas-7/', webformatURL: 'https://pixabay.com/get/abc_640.png', largeImageURL: 'https://pixabay.com/get/abc_1280.png', user: 'artist', user_id: 99, tags: 'christmas, ornament' };
function environment() {
 const cache = new Map<string, string>();
 return { PIXABAY_API_KEY: 'test-only-provider-key', NOTIFY: { get: async (key: string) => cache.get(key) ?? null, put: async (key: string, value: string) => { cache.set(key, value); } } } as any;
}

test('requests safe illustrations, hides the key, maps hits and caches results', async () => {
 const env = environment(); let calls = 0;
 const upstream = async (url: any) => {
  calls++;
  assert.equal(url.hostname, 'pixabay.com');
  assert.equal(url.searchParams.get('key'), env.PIXABAY_API_KEY);
  assert.equal(url.searchParams.get('q'), 'christmas party');
  assert.equal(url.searchParams.get('image_type'), 'illustration');
  assert.equal(url.searchParams.get('safesearch'), 'true');
  return Response.json({ totalHits: 100, hits: [hit] });
 };
 const request = new Request('https://example.org/v1/covers/pixabay?query=christmas%20%20party');
 const data = await (await pixabayCovers(request, env, upstream as any)).json() as any;
 assert.equal(data.photos[0].imageURL, hit.largeImageURL);
 assert.equal(data.photos[0].photographerURL, 'https://pixabay.com/users/artist-99/');
 assert.equal(data.photos[0].alt, hit.tags);
 assert.equal(data.hasMore, true);
 assert.ok(!JSON.stringify(data).includes(env.PIXABAY_API_KEY));
 await pixabayCovers(request, env, upstream as any);
 assert.equal(calls, 1);
});

test('drops hits hosted elsewhere and stops paging at the total', async () => {
 const response = await pixabayCovers(new Request('https://example.org/v1/covers/pixabay'), environment(), (async (url: any) => {
  assert.equal(url.searchParams.has('q'), false);
  return Response.json({ totalHits: 1, hits: [{ ...hit, largeImageURL: 'https://attacker.example/a.png' }] });
 }) as any);
 const data = await response.json() as any;
 assert.deepEqual(data.photos, []);
 assert.equal(data.hasMore, false);
});

test('rejects bad input, missing key and rate limits without leaking upstream bodies', async () => {
 const env = environment();
 assert.equal((await pixabayCovers(new Request('https://example.org/v1/covers/pixabay?page=0'), env)).status, 400);
 assert.equal((await pixabayCovers(new Request('https://example.org/v1/covers/pixabay'), { ...env, PIXABAY_API_KEY: undefined })).status, 503);
 const response = await pixabayCovers(new Request('https://example.org/v1/covers/pixabay'), env, (async () => new Response('private diagnostics', { status: 429 })) as any);
 assert.equal(response.status, 429);
 assert.ok(!(await response.text()).includes('private diagnostics'));
});
