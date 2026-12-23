import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { alertFor, checkSavedChanges, detectChanges, laurierEvents, laurierListings, linkPushDevice, type Listing } from '../src/changes.ts';

function environment() {
 const db = new DatabaseSync(':memory:');
 for (const file of ['0001_saves.sql', '0004_saved_event_changes.sql']) {
  db.exec(readFileSync(new URL(`../migrations/${file}`, import.meta.url), 'utf8'));
 }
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
 return { db, env: { SAVES: { prepare } } as any };
}

const now = 1_797_000_000;
const hour = 3600;
const listing = (id: string, overrides: Partial<Listing> = {}): Listing =>
 ({ id, branch: 'studentsUnion', title: 'Trivia Night', start: now + 48 * hour, place: '', ...overrides });
const both = new Set(['studentsUnion', 'laurier'] as const);

test('detects cancellations, new times, new places and removals inside the listed dates', () => {
 const previous = [
  listing('rubric-1'), listing('rubric-2'), listing('wlu-a', { branch: 'laurier', place: 'Turret' }), listing('rubric-3'),
  listing('rubric-4', { start: now + 60 * 24 * hour }), listing('wlu-b', { branch: 'laurier' }), listing('rubric-5', { start: now + hour }),
 ].map((row) => ({ ...row, removed: false }));
 const live = [
  listing('rubric-1', { title: 'CANCELLED - Trivia Night' }),
  listing('rubric-2', { start: now + 50 * hour }),
  listing('wlu-a', { branch: 'laurier', place: 'Concourse' }),
  listing('rubric-9', { start: now + 30 * 24 * hour }),
 ];
 const { changes, updates } = detectChanges(previous, live, new Set(['studentsUnion']), now);
 assert.deepEqual(changes.map((c) => [c.event.id, c.kind.type]), [
  ['rubric-1', 'cancelled'], ['rubric-2', 'rescheduled'], ['wlu-a', 'moved'], ['rubric-3', 'removed'],
 ]);
 assert.ok(updates.find((row) => row.id === 'rubric-3')?.removed);
 assert.equal(alertFor(changes[3]).body, '“Trivia Night” (Sun, Dec 13) was taken off the Students’ Union calendar. It may be cancelled, so check with the host.');
});

test('pushes each change once to every push-enabled phone that saved it', async () => {
 const { db, env } = environment();
 const phoneA = '0b6f2c1e-9d4a-4c7e-8f21-3a5b6c7d8e9f', phoneB = '1c7a3d2f-0e5b-4d8f-9a32-4b6c7d8e9f0a', noPush = '2d8b4e3a-1f6c-4e9a-8b43-5c7d8e9f0a1b';
 await linkPushDevice(env, phoneA, 'a'.repeat(64), 'production');
 await linkPushDevice(env, phoneB, 'b'.repeat(64), 'sandbox');
 for (const [event, device] of [['rubric-1', phoneA], ['rubric-1', phoneB], ['rubric-1', noPush], ['wlu-x-1797000000', phoneA]]) {
  db.prepare('INSERT INTO saves (event_id, device_id, saved_at) VALUES (?, ?, 0)').run(event, device);
 }
 const sent: [string, string][] = [];
 const send = async (target: { token: string }, alert: { title: string }) => { sent.push([target.token[0], alert.title]); return target.token[0] === 'b' ? 410 : 200; };

 assert.equal((await checkSavedChanges(env, [listing('rubric-1')], both, send, now)).length, 0);
 assert.equal(sent.length, 0);
 const moved = [listing('rubric-1', { start: now + 49 * hour })];
 assert.equal((await checkSavedChanges(env, moved, both, send, now)).length, 1);
 assert.deepEqual(sent, [['a', 'Time changed'], ['b', 'Time changed']]);
 // Phone B's token was rejected, so it's unlinked; a repeat run with the same listing sends nothing new.
 assert.equal((db.prepare('SELECT COUNT(*) AS n FROM push_devices').get() as any).n, 1);
 assert.equal((await checkSavedChanges(env, moved, both, send, now)).length, 0);
 assert.equal(sent.length, 2);
 // Removal is told once, not on every run while it stays off the calendar.
 const other = [listing('rubric-7', { start: now + 90 * hour })];
 assert.equal((await checkSavedChanges(env, other, both, send, now))[0]?.kind.type, 'removed');
 assert.equal((await checkSavedChanges(env, other, both, send, now)).length, 0);
 // Unsaving stops the watch.
 db.prepare('DELETE FROM saves WHERE event_id = ?').run('rubric-1');
 await checkSavedChanges(env, other, both, send, now);
 assert.equal((db.prepare('SELECT COUNT(*) AS n FROM watched_events').get() as any).n, 0);
});

test('reads one-off Laurier events with the app’s IDs and place text', () => {
 const listings = laurierListings({ events: [
  { id: 'abc123', title: 'Today&apos;s Outlook', startDate: '2027-02-25T14:30-0500', recurringEvent: 'false',
    additionDetails: [{ icon: 'fas fa-building', text: 'Lazaridis Hall <b>Atrium</b>' }] },
  { id: 'def456', title: 'Weekly Yoga', startDate: '2027-02-26T09:00-0500', recurringEvent: 'true' },
 ] });
 assert.deepEqual(listings, [{ id: 'wlu-abc123', branch: 'laurier', title: 'Today’s Outlook', start: Date.parse('2027-02-25T19:30Z') / 1000, place: 'Lazaridis Hall Atrium' }]);
});

test('new Laurier events carry the organizer ID the app follows', () => {
 const events = laurierEvents({ events: [
  { id: 'aa1', title: 'Summer Job Expo', startDate: '2027-01-14T10:30-0500', contactDetails: { name: 'Career Centre' } },
  { id: 'bb2', title: 'Weekly Yoga', startDate: '2027-01-15T09:00-0500', recurringEvent: 'true', filter6: ['Athletics &amp; Recreation'] },
  { id: 'cc3', title: 'Open House', startDate: '2027-01-16', contactDetails: { name: '' } },
 ] });
 assert.deepEqual(events.map((e) => [e.key, e.eventID, e.organizerID, e.organizerName]), [
  ['wlu-aa1', 'wlu-aa1', 'wlu-organization-career centre', 'Career Centre'],
  ['wlu-bb2', undefined, 'wlu-organization-athletics &amp; recreation', 'Athletics & Recreation'],
  ['wlu-cc3', 'wlu-cc3', 'wlu-organization-wilfrid laurier university', 'Wilfrid Laurier University'],
 ]);
});
