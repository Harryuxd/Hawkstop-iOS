import { test } from 'node:test';
import assert from 'node:assert/strict';
import { athleticsRows, buildFeed, laurierRows, plainText, richText, rubricRows, torontoEpoch } from '../src/web.ts';

test('converts Toronto wall-clock time across daylight saving', () => {
 assert.equal(torontoEpoch(2026, 12, 12, 19, 0), Date.parse('2026-12-12T19:00:00-05:00') / 1000);
 assert.equal(torontoEpoch(2026, 7, 1, 9, 30), Date.parse('2026-07-01T09:30:00-04:00') / 1000);
});

test('reads Rubric search rows', () => {
 const [event] = rubricRows([{ destination: '/?eid=96578', sortindex: 1796145600, title: '3 weeks of giveaways', image: 'https://resources.hellorubric.com/a.png',
  societyname: 'Bangladeshi Students Association', societylogo: 'https://resources.hellorubric.com/b.png', subtitle: 'Other', priceTag: 'Free' }]);
 assert.equal(event.id, 'rubric-96578');
 assert.equal(event.source, 'su');
 assert.equal(event.campus, 'Waterloo');
 assert.deepEqual(event.topics, []);
 assert.equal(event.url, 'https://campus.hellorubric.com/?eid=96578');
 assert.equal(rubricRows([{ destination: '/nothing', sortindex: 1, title: 'x' }]).length, 0);
});

test('reads Laurier events with place, topics and recurring IDs', () => {
 const events = laurierRows({ events: [
  { id: 'abc', title: 'Economic Outlook 2027: Today&apos;s decisions', url: 'https://events.wlu.ca/x.html', startDate: '2027-02-25T14:30-0500', endDate: '2027-02-25T16:00-0500',
   allDay: 'false', recurringEvent: 'false', image: { url: 'https://events.wlu.ca/i.png' }, additionDetails: [{ icon: 'fas fa-building', text: 'Lazaridis Hall Atrium' }],
   filter1: ['Waterloo'], filter3: ['Academics and Research'] },
  { id: 'rec', title: 'Weekly yoga', startDate: '2027-01-05', allDay: 'true', recurringEvent: 'true' },
 ] });
 assert.equal(events[0].title, 'Economic Outlook 2027: Today’s decisions');
 assert.equal(events[0].place, 'Lazaridis Hall Atrium');
 assert.equal(events[0].end! - events[0].start, 90 * 60);
 assert.deepEqual(events[0].topics, ['Academics and Research']);
 assert.equal(events[1].id, `wlu-rec-${torontoEpoch(2027, 1, 5, 0, 0)}`);
 assert.equal(events[1].allDay, true);
});

test('reads athletics games, results and drops cancelled ones', () => {
 const site = { host: 'https://laurierathletics.com', campus: 'Waterloo', prefix: 'laurier-athletics-' };
 const game = { id: 1, date: '2026-11-29T18:00:00', time: '6:00 PM', location: 'Inch Park, Hamilton', location_indicator: 'A', status: 'A',
  sport: { title: 'Ringette' }, opponent: { title: 'McMaster', image: { filename: 'l13.png', path: '/images/logos' } },
  result: { status: 'L', team_score: '4', opponent_score: '5', postscore_info: 'SO' } };
 const [event] = athleticsRows([{ events: [game, { ...game, id: 2, status: 'Cancelled' }] }], site);
 assert.equal(event.title, 'Laurier Ringette at McMaster');
 assert.equal(event.home, false);
 assert.equal(event.image, 'https://laurierathletics.com/images/logos/l13.png');
 assert.deepEqual(event.result, { outcome: 'L', us: '4', them: '5', note: 'SO' });
 assert.equal(event.start, torontoEpoch(2026, 11, 29, 18, 0));
 assert.equal(athleticsRows([{ events: [{ ...game, id: 3, status: 'Cancelled' }] }], site).length, 0);
});

test('keeps going when a source fails and reports which', async () => {
 const fetcher = (async (input: RequestInfo | URL) => {
  const url = String(input);
  if (url.includes('events.wlu.ca')) return Response.json({ events: [{ id: 'a', title: 'Talk', startDate: '2030-01-01T10:00-0500' }] });
  return new Response('down', { status: 503 });
 }) as typeof fetch;
 const feed = await buildFeed(torontoEpoch(2029, 12, 1, 0, 0), fetcher);
 assert.deepEqual(feed.sources, { su: false, laurier: true, athletics: false });
 assert.equal(feed.events.length, 1);
});

test('turns HTML descriptions into text with line breaks', () => {
 assert.equal(plainText('<b>Hi</b> &amp; welcome&nbsp;all'), 'Hi & welcome all');
 assert.equal(richText('<p>One</p><p>Two<br>Three</p><ul><li>A</li></ul>'), 'One\nTwo\nThree\n• A');
});
