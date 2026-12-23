import { test } from 'node:test';
import assert from 'node:assert/strict';
import { reportBucketFeedback } from '../src/reports.ts';

function environment() {
 const kv = new Map<string, string>();
 return {
  DISCORD_BUCKET_WEBHOOK: 'https://discord.example/webhook',
  NOTIFY: { get: async (key: string) => kv.get(key) ?? null, put: async (key: string, value: string) => { kv.set(key, value); } },
 } as any;
}

async function send(env: any, body: unknown) {
 const posted: any[] = [];
 const original = globalThis.fetch;
 globalThis.fetch = (async (_url: string, init: RequestInit) => { posted.push(JSON.parse(String(init.body))); return new Response(null, { status: 204 }); }) as any;
 try {
  const response = await reportBucketFeedback(new Request('https://example.org/v1/bucket-feedback', { method: 'POST', body: JSON.stringify(body) }), env);
  return { status: response.status, posted };
 } finally {
  globalThis.fetch = original;
 }
}

test('a missing experience reaches Discord without pinging anyone', async () => {
 const { status, posted } = await send(environment(), { kind: 'missing', suggestion: 'Skate at Waterloo Park @everyone', campus: 'Waterloo', message: 'Every winter', platform: 'iOS' });
 assert.equal(status, 200);
 const embed = posted[0].embeds[0];
 assert.match(embed.title, /^💡 Missing: Skate at Waterloo Park/);
 assert.doesNotMatch(embed.title, /@everyone/);
 assert.deepEqual(posted[0].allowed_mentions, { parse: [] });
});

test('item feedback needs a known reason and the experience title', async () => {
 assert.equal((await send(environment(), { kind: 'item', itemTitle: 'Go to Homecoming', reason: 'Nope' })).status, 400);
 assert.equal((await send(environment(), { kind: 'item', reason: 'Wrong photo' })).status, 400);
 const { status, posted } = await send(environment(), { kind: 'item', itemID: 'homecoming', itemTitle: 'Go to Homecoming', reason: 'Wrong photo' });
 assert.equal(status, 200);
 assert.equal(posted[0].embeds[0].fields[0].value, 'Wrong photo');
});

test('empty feedback is rejected and a device is capped per hour', async () => {
 const env = environment();
 assert.equal((await send(env, { kind: 'general', message: '  ' })).status, 400);
 for (let i = 0; i < 10; i++) assert.equal((await send(env, { kind: 'general', message: `idea ${i}` })).status, 200);
 assert.equal((await send(env, { kind: 'general', message: 'one more' })).status, 429);
});

test('feedback is refused until the webhook secret is set', async () => {
 assert.equal((await send({ ...environment(), DISCORD_BUCKET_WEBHOOK: undefined }, { kind: 'general', message: 'hi' })).status, 503);
});
