import { test } from 'node:test';
import assert from 'node:assert/strict';
import { publicLinkRoute, escapeHTML, formatStart } from '../src/links.ts';

const base = 'https://wluhawkstop.ca';
const get = (path: string, method = 'GET') => publicLinkRoute(new Request(base + path, { method }));

test('serves the apple-app-site-association file as JSON without a redirect', async () => {
 for (const path of ['/.well-known/apple-app-site-association', '/apple-app-site-association']) {
  const response = get(path)!;
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('content-type'), 'application/json');
  const body = await response.json() as any;
  assert.deepEqual(body.applinks.details[0].appIDs, ['JCYY9VGSY4.ca.hawkstop.wlu']);
  assert.equal(body.applinks.details[0].components[0]['/'], '/e/*');
 }
});

test('renders an event page with Open Graph tags from the link', async () => {
 const query = new URLSearchParams({
  t: 'Pottery Smash', s: '1797000000', v: 'Lazaridis Hall, Waterloo', o: 'Laurier Arts Club',
  p: 'https://cdn.example.com/poster.png', u: 'https://campus.hellorubric.com/?eid=123',
 });
 const response = get(`/e/rubric-123?${query}`)!;
 assert.equal(response.status, 200);
 assert.match(response.headers.get('content-type')!, /^text\/html/);
 const html = await response.text();
 assert.match(html, /<meta property="og:title" content="Pottery Smash">/);
 assert.match(html, /<meta property="og:image" content="https:\/\/cdn.example.com\/poster.png">/);
 assert.match(html, /<meta name="twitter:card" content="summary_large_image">/);
 assert.match(html, /Hosted by Laurier Arts Club/);
 assert.match(html, /href="hawkstop:\/\/e\/rubric-123\?t=Pottery\+Smash/);
 assert.match(html, /View listing on campus.hellorubric.com/);
 assert.ok(html.includes(formatStart(1797000000, false)));
});

test('escapes every field and drops non-https links', async () => {
 const query = new URLSearchParams({
  t: '<script>alert("x")</script>', o: `O'Brien & Co`, p: 'javascript:alert(1)', u: 'http://example.com/',
 });
 const html = await get(`/e/%3Cb%3E?${query}`)!.text();
 assert.ok(!html.includes('<script>'));
 assert.ok(html.includes('&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;'));
 assert.ok(html.includes('O&#39;Brien &amp; Co'));
 assert.ok(!html.includes('javascript:'));
 assert.ok(!html.includes('og:image'));
 assert.ok(!html.includes('View listing'));
 assert.ok(html.includes('href="hawkstop://e/%3Cb%3E'));
});

test('a bare event link still renders a page', async () => {
 const response = get('/e/rubric-9')!;
 assert.equal(response.status, 200);
 assert.match(await response.text(), /<h1>An event on Hawkstop<\/h1>/);
});

test('leaves other paths to the API and rejects malformed links', () => {
 assert.equal(get('/v1/health'), null);
 assert.equal(get('/e/'), null);
 assert.equal(get('/e/a/b'), null);
 assert.equal(get('/e/%E0%A4%A')!.status, 404);
 assert.equal(get('/e/rubric-1', 'POST')!.status, 405);
 assert.equal(get('/e/rubric-1', 'HEAD')!.status, 200);
});

test('date-only events show the date without a time', () => {
 const text = formatStart(1797000000, true);
 assert.ok(!/\d:\d\d/.test(text));
 assert.equal(escapeHTML(`<a href="x">'&'</a>`), '&lt;a href=&quot;x&quot;&gt;&#39;&amp;&#39;&lt;/a&gt;');
});
