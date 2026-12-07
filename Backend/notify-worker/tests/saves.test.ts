import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { recordSave, saveCounts } from '../src/saves.ts';

function environment() {
 const db = new DatabaseSync(':memory:');
 db.exec(readFileSync(new URL('../migrations/0001_saves.sql', import.meta.url), 'utf8'));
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
 return { SAVES: { prepare } } as any;
}
const deviceA = '0b6f2c1e-9d4a-4c7e-8f21-3a5b6c7d8e9f';
const deviceB = '1c7a3d2f-0e5b-4d8f-9a32-4b6c7d8e9f0a';
const save = (env: any, deviceID: string, saved: boolean, eventID = 'rubric-123') =>
 recordSave(new Request('https://example.org/v1/saves', { method: 'POST', body: JSON.stringify({ eventID, deviceID, saved }) }), env)
  .then((response) => response.json() as Promise<any>);
const counts = (env: any, ids: unknown[]) =>
 saveCounts(new Request('https://example.org/v1/saves/counts', { method: 'POST', body: JSON.stringify({ ids }) }), env)
  .then((response) => response.json() as Promise<any>);

test('each device counts once and unsaving lowers the total', async () => {
 const env = environment();
 assert.equal((await save(env, deviceA, true)).count, 1);
 assert.equal((await save(env, deviceA, true)).count, 1);
 assert.equal((await save(env, deviceB, true)).count, 2);
 assert.equal((await save(env, deviceA, false)).count, 1);
 assert.equal((await save(env, deviceA, false)).count, 1);
 assert.deepEqual((await counts(env, ['rubric-123', 'rubric-999'])).counts, { 'rubric-123': 1 });
});

test('rejects malformed saves and ignores invalid ids in count lookups', async () => {
 const env = environment();
 const bad = await recordSave(new Request('https://example.org/v1/saves', { method: 'POST', body: JSON.stringify({ eventID: 'rubric-1', deviceID: 'not-a-uuid', saved: true }) }), env);
 assert.equal(bad.status, 400);
 assert.deepEqual((await counts(env, ['bad id!', 42])).counts, {});
});

test('count lookups past the D1 parameter limit still return every event', async () => {
 const env = environment();
 await save(env, deviceA, true, 'rubric-150');
 await save(env, deviceA, true, 'rubric-5');
 const ids = Array.from({ length: 180 }, (_, index) => `rubric-${index}`);
 assert.deepEqual((await counts(env, ids)).counts, { 'rubric-5': 1, 'rubric-150': 1 });
});
