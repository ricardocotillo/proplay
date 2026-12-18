import {onRequest} from 'firebase-functions/v2/https';
import {getFirestore} from 'firebase-admin/firestore';
import {buildEventMeta, injectMeta, PublicEventDoc} from './eventPreview';

const ID_RE = /^\/events\/([A-Za-z0-9_-]{1,64})\/?$/;
const CACHE_EVENT = 'public, max-age=60, s-maxage=60';
const CACHE_GENERIC = 'public, max-age=0, s-maxage=60';
const BASE_URL = process.env.BASE_HTML_URL ?? 'https://proplayapp.com/index.html';

type Deps = {
  getEvent(id: string): Promise<PublicEventDoc | undefined>;
  getBaseHtml(): Promise<string>;
  now(): Date;
};

/** Caches the fetched base HTML for ttlMs; serves stale on a failed refresh, throws when cold. */
export function makeBaseHtmlLoader(
  fetchFn: () => Promise<string>, ttlMs: number, nowFn: () => number = Date.now,
): () => Promise<string> {
  let cached: {html: string; at: number} | undefined;
  return async () => {
    if (cached && nowFn() - cached.at < ttlMs) return cached.html;
    try {
      const html = await fetchFn();
      if (!html.trim() || !html.includes('<head')) throw new Error('base html invalid');
      cached = {html, at: nowFn()};
    } catch (e) {
      if (!cached) throw e;
      cached.at = nowFn(); // retry once per TTL during an outage
      console.error('base html refresh failed, serving stale:', (e as Error).message);
    }
    return cached.html;
  };
}

export async function renderEventPage(path: string, deps: Deps):
  Promise<{status: number; html: string; cache: string}> {
  let base: string;
  try {
    base = await deps.getBaseHtml();
  } catch (e) {
    console.error('base html unavailable:', (e as Error).message);
    return {status: 502, html: 'Service unavailable', cache: 'no-store'};
  }
  const generic = {status: 200, html: base, cache: CACHE_GENERIC};
  const id = ID_RE.exec(path)?.[1];
  if (!id) return generic;
  try {
    const event = await deps.getEvent(id);
    const meta = event && buildEventMeta(id, event, deps.now());
    if (!meta) return generic;
    return {status: 200, html: injectMeta(base, meta), cache: CACHE_EVENT};
  } catch (e) {
    console.error('event page fell back to generic:', (e as Error).message);
    return generic;
  }
}

const loadBase = makeBaseHtmlLoader(async () => {
  const res = await fetch(BASE_URL, {signal: AbortSignal.timeout(3000)});
  if (!res.ok) throw new Error(`base html HTTP ${res.status}`);
  return res.text();
}, 60_000);

export const eventPage = onRequest({region: 'southamerica-east1', invoker: 'public'}, async (req, res) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    res.status(405).set('Allow', 'GET, HEAD').send('Method not allowed');
    return;
  }
  const r = await renderEventPage(req.path, {
    getEvent: async (id) => {
      const snap = await getFirestore().doc(`publicEvents/${id}`).get();
      return snap.exists ? (snap.data() as PublicEventDoc) : undefined;
    },
    getBaseHtml: loadBase,
    now: () => new Date(),
  });
  res.status(r.status).set({
    'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': r.cache,
  });
  res.send(r.html);
});
