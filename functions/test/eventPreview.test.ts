import {test} from 'node:test';
import assert from 'node:assert/strict';
import {
  escapeHtml, stableHash, sportOgImage, buildEventMeta, injectMeta,
} from '../src/eventPreview';

const ts = (iso: string) => ({toDate: () => new Date(iso)});
const NOW = new Date('2026-12-19T12:00:00Z');
const G = 'https://proplayapp.com/og-image.jpg';

test('escapeHtml', () => {
  assert.equal(escapeHtml('<a href="x">&\''), '&lt;a href=&quot;x&quot;&gt;&amp;&#39;');
});

test('stableHash', () => {
  assert.equal(stableHash('abc'), 96354);
  assert.equal(stableHash(''), 0);
});

test('sportOgImage', () => {
  assert.deepEqual(sportOgImage('fútbol', 'abc'),
    {url: 'https://proplayapp.com/og/futbol-1.jpg', width: 960, height: 504});
  assert.match(sportOgImage('baloncesto', 'abc').url, /baloncesto-1\.jpg$/);
  assert.deepEqual(sportOgImage('cricket', 'abc'), {url: G, width: 1200, height: 630});
  assert.deepEqual(sportOgImage(undefined, 'abc'), {url: G, width: 1200, height: 630});
});

const ev = {
  title: 'Pichanga "viernes"', sport: 'fútbol', district: 'Miraflores',
  costPerPlayer: 15, eventDate: ts('2026-12-20T00:00:00Z'),
};

test('buildEventMeta full description', () => {
  const m = buildEventMeta('e1', ev, NOW)!;
  assert.equal(m.description, 'Sáb 19 dic · 7:00 pm · Miraflores · S/ 15');
  assert.equal(m.url, 'https://proplayapp.com/events/e1');
  assert.equal(m.title, 'Pichanga "viernes"');
  assert.equal(m.imageWidth, 960);
});

test('buildEventMeta price, place, gaps', () => {
  assert.match(buildEventMeta('e', {...ev, costPerPlayer: 12.5}, NOW)!.description, /S\/ 12\.50$/);
  assert.match(buildEventMeta('e', {...ev, costPerPlayer: 0}, NOW)!.description, /Gratis$/);
  assert.match(buildEventMeta('e', {...ev, district: undefined, locationAddress: 'Av. X 1'}, NOW)!.description, /Av\. X 1/);
  const bare = buildEventMeta('e', {title: 't', costPerPlayer: 15}, NOW)!;
  assert.equal(bare.description, 'S/ 15');
});

test('buildEventMeta banner', () => {
  const m = buildEventMeta('e', {...ev, bannerUrl: 'https://x/y.jpg'}, NOW)!;
  assert.equal(m.image, 'https://x/y.jpg');
  assert.equal(m.imageWidth, undefined);
  assert.equal(m.imageHeight, undefined);
  for (const b of ['http://x/y.jpg', '']) {
    assert.match(buildEventMeta('e', {...ev, bannerUrl: b}, NOW)!.image, /og\/futbol-\d\.jpg$/);
  }
});

test('buildEventMeta past and missing title', () => {
  const h = 3600e3;
  const at = (ms: number) => ts(new Date(NOW.getTime() + ms).toISOString());
  assert.equal(buildEventMeta('e', {...ev, eventDate: at(-4 * h)}, NOW), null);
  assert.notEqual(buildEventMeta('e', {...ev, eventDate: at(-2 * h)}, NOW), null);
  assert.notEqual(buildEventMeta('e', {...ev, eventDate: at(-5 * h), eventEndDate: at(-1 * h)}, NOW), null);
  assert.equal(buildEventMeta('e', {...ev, title: undefined}, NOW), null);
});

const HTML = `<head>
<meta name="description" content="old" />
<meta property="og:type" content="website" />
<meta property="og:site_name" content="ProPlay" />
<meta property="og:title" content="old" />
<meta content="old" property="og:description" />
<meta property="og:url" content="old" />
<meta property="og:image" content="old" />
<meta property="og:image:width" content="1200" />
<meta property="og:image:height" content="630" />
<meta name="twitter:card" content="summary_large_image" />
<meta name="twitter:image" content="old" />
<title>old</title>
</head>`;

test('injectMeta escapes and keeps other tags', () => {
  const evil = '</title><script>alert(1)</script>"';
  const m = buildEventMeta('e', {...ev, title: evil}, NOW)!;
  const out = injectMeta(HTML, m);
  assert.ok(!out.includes('<script>'));
  const esc = escapeHtml(evil);
  assert.ok(out.includes(`<title>${esc}</title>`));
  assert.ok(out.includes(`property="og:title" content="${esc}"`));
  assert.ok(out.includes('og:site_name" content="ProPlay"'));
  assert.ok(out.includes('og:type" content="website"'));
  assert.ok(out.includes('twitter:card" content="summary_large_image"'));
  assert.ok(out.includes('og:image:width" content="960"'));
  assert.ok(out.includes('og:image:height" content="504"'));
  assert.ok(out.includes('og:url" content="https://proplayapp.com/events/e"'));
  assert.ok(!out.includes('"old"') && !out.includes('>old<'));
});

test('injectMeta banner drops image size tags', () => {
  const m = buildEventMeta('e', {...ev, bannerUrl: 'https://x/y.jpg?a=1&b=2'}, NOW)!;
  const out = injectMeta(HTML, m);
  assert.ok(!out.includes('og:image:width') && !out.includes('og:image:height'));
  assert.ok(out.includes('content="https://x/y.jpg?a=1&amp;b=2"'));
});

test('stableHash matches Dart on overflow', () => {
  assert.equal(stableHash('abcdefghij'), 1513165989);
  assert.match(sportOgImage('fútbol', 'abcdefghij').url, /futbol-1\.jpg$/);
});

test('non-numeric or invalid cost omits the price', () => {
  for (const c of [null, '15', NaN, -3]) {
    const m = buildEventMeta('e', {...ev, costPerPlayer: c as unknown as number}, NOW)!;
    assert.equal(m.description, 'Sáb 19 dic · 7:00 pm · Miraflores');
  }
});

test('buildEventMeta rejects blank or non-string titles', () => {
  const now = new Date('2026-12-17T12:00:00Z');
  assert.equal(buildEventMeta('a', {title: '   '}, now), null);
  assert.equal(buildEventMeta('a', {title: 42 as any}, now), null);
});

test('non-string district is ignored; empty description keeps the originals', () => {
  const now = new Date('2026-12-17T12:00:00Z');
  const m = buildEventMeta('a', {title: 'T', district: {} as any, locationAddress: 5 as any}, now)!;
  assert.ok(!m.description.includes('[object'));
  assert.equal(m.description, '');
  const html = '<head><meta name="description" content="orig" />' +
    '<meta property="og:description" content="orig" /><title>x</title></head>';
  const out = injectMeta(html, m);
  assert.match(out, /name="description" content="orig"/);
  assert.match(out, /og:description" content="orig"/);
});
