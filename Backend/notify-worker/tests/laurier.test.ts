import { test } from 'node:test';
import assert from 'node:assert/strict';
import { laurierCovers } from '../src/laurier.ts';

const source = {
 albums: [{ id: 'waterloo', title: 'Waterloo' }, { id: 'milton', title: 'Milton' }],
 photos: [
  ...Array.from({ length: 30 }, (_, i) => ({ id: 1000 + i, album: 'waterloo', title: `Aerial of Waterloo campus ${i}` })),
  { id: 2000, album: 'milton', title: 'Exterior of the Milton campus in the winter' },
 ],
};
const get = async (path: string) => (await laurierCovers(new Request('https://api.example.org' + path), source)).json() as Promise<any>;

test('album IDs filter and paginate, with asset URLs on the request origin', async () => {
 const first = await get('/v1/covers/laurier?query=waterloo');
 assert.equal(first.photos.length, 24);
 assert.equal(first.hasMore, true);
 assert.equal(first.photos[0].thumbnailURL, 'https://api.example.org/covers/laurier/1000_t.jpg');
 assert.equal(first.photos[0].photographer, 'Wilfrid Laurier University');
 const second = await get('/v1/covers/laurier?query=waterloo&page=2');
 assert.equal(second.photos.length, 6);
 assert.equal(second.hasMore, false);
});

test('free text matches every word of the title; empty query lists everything', async () => {
 assert.deepEqual((await get('/v1/covers/laurier?query=milton%20winter')).photos.map((p: any) => p.id), [2000]);
 assert.equal((await get('/v1/covers/laurier?query=milton%20summer')).photos.length, 0);
 assert.equal((await get('/v1/covers/laurier')).photos.length, 24);
});

test('rejects bad input', async () => {
 assert.equal(laurierCovers(new Request('https://api.example.org/v1/covers/laurier?page=0'), source).status, 400);
 assert.equal(laurierCovers(new Request('https://api.example.org/v1/covers/laurier', { method: 'POST' }), source).status, 405);
});
