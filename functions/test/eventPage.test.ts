import {test} from 'node:test';
import assert from 'node:assert/strict';
import {renderEventPage, makeBaseHtmlLoader} from '../src/eventPage';

const BASE = '<html><head><title>ProPlay</title>' +
  '<meta property="og:title" content="ProPlay" /></head></html>';
const NOW = new Date('2026-12-17T12:00:00Z');
const at = (iso: string) => ({toDate: () => new Date(iso)});
const GENERIC_CACHE = 'public, max-age=0, s-maxage=60';

function deps(event: any, counter = {n: 0}) {
  return {
    getEvent: async () => { counter.n++; if (event instanceof Error) throw event; return event; },
    getBaseHtml: async () => BASE,
    now: () => NOW,
  };
}
const generic = (r: {status: number; html: string; cache: string}) => {
  assert.equal(r.status, 200);
  assert.equal(r.html, BASE);
  assert.equal(r.cache, GENERIC_CACHE);
};

test('valid public event injects og:title', async () => {
  const r = await renderEventPage('/events/abc123',
    deps({title: 'Pichanga', sport: 'fútbol', eventDate: at('2026-12-20T20:00:00Z')}));
  assert.equal(r.status, 200);
  assert.match(r.html, /property="og:title" content="Pichanga"/);
  assert.equal(r.cache, 'public, max-age=60, s-maxage=60');
});

test('missing event and past event are generic', async () => {
  generic(await renderEventPage('/events/abc', deps(undefined)));
  generic(await renderEventPage('/events/abc',
    deps({title: 'Old', eventDate: at('2026-12-01T20:00:00Z')})));
});

test('bad ids never reach getEvent', async () => {
  const c = {n: 0};
  for (const p of ['/events/../x', '/events/a b', '/events/', '/events/' + 'a'.repeat(65)]) {
    generic(await renderEventPage(p, deps({title: 'X'}, c)));
  }
  assert.equal(c.n, 0);
});

test('getEvent throwing is generic', async () => {
  generic(await renderEventPage('/events/abc', deps(new Error('boom'))));
});

test('malformed date is generic, not a throw', async () => {
  generic(await renderEventPage('/events/abc',
    deps({title: 'X', sport: 'fútbol', eventDate: {toDate: () => new Date(NaN)}})));
});

test('base html failure is 502 no-store', async () => {
  const r = await renderEventPage('/events/abc', {
    ...deps(undefined), getBaseHtml: async () => { throw new Error('down'); },
  });
  assert.equal(r.status, 502);
  assert.equal(r.cache, 'no-store');
  assert.ok(r.html.length < 100 && !r.html.includes('<'));
});

test('loader: caches, serves stale after failed refresh, cold failure throws', async () => {
  let t = 0, calls = 0, fail = false;
  const load = makeBaseHtmlLoader(async () => {
    calls++;
    if (fail) throw new Error('x');
    return '<head>v' + calls;
  }, 60_000, () => t);
  assert.equal(await load(), '<head>v1');
  t = 30_000;
  assert.equal(await load(), '<head>v1');
  assert.equal(calls, 1);
  t = 61_000; fail = true;
  assert.equal(await load(), '<head>v1'); // stale
  assert.equal(calls, 2);
  t = 90_000;
  assert.equal(await load(), '<head>v1'); // within TTL of the failure: no refetch
  assert.equal(calls, 2);
  t = 122_000; fail = false;
  assert.equal(await load(), '<head>v3'); // past TTL: fetches and recovers

  const cold = makeBaseHtmlLoader(async () => { throw new Error('x'); }, 1, () => 0);
  await assert.rejects(cold());
});

test('loader rejects empty or non-html bodies: stale kept warm, throws cold', async () => {
  for (const bad of ['', '  \n', '<p>x</p>']) {
    let t = 0, body = '<head>ok';
    const load = makeBaseHtmlLoader(async () => body, 10, () => t);
    assert.equal(await load(), '<head>ok');
    t = 20; body = bad;
    assert.equal(await load(), '<head>ok');
    await assert.rejects(makeBaseHtmlLoader(async () => bad, 10, () => 0)());
  }
});
