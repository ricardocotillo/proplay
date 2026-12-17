// Pure logic for per-event link previews (see eventPage.ts for the HTTP side).
const SITE = 'https://proplayapp.com';
const GENERIC = {url: `${SITE}/og-image.jpg`, width: 1200, height: 630};
const SPORT_SLUG: Record<string, string> = {
  'fútbol': 'futbol', baloncesto: 'baloncesto', voleibol: 'voleibol',
};
const DAYS: Record<string, string> = {
  Mon: 'Lun', Tue: 'Mar', Wed: 'Mié', Thu: 'Jue', Fri: 'Vie', Sat: 'Sáb', Sun: 'Dom',
};
const MONTHS = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const PAST_GRACE_MS = 3 * 3600e3;

export type PublicEventDoc = {
  title?: string; sport?: string; eventDate?: {toDate(): Date};
  eventEndDate?: {toDate(): Date}; district?: string; locationAddress?: string;
  costPerPlayer?: number; bannerUrl?: string;
};

export function escapeHtml(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

export function stableHash(s: string): number {
  let h = 0;
  for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) & 0x7fffffff;
  return h;
}

export function sportOgImage(sport: string | undefined, id: string):
  {url: string; width?: number; height?: number} {
  const slug = sport ? SPORT_SLUG[sport] : undefined;
  if (!slug) return {...GENERIC};
  return {url: `${SITE}/og/${slug}-${(stableHash(id) % 3) + 1}.jpg`, width: 960, height: 504};
}

// en-US parts have stable names; map them to Spanish ourselves (ICU es output varies).
function dateLine(d: Date): string {
  const p: Record<string, string> = {};
  for (const x of new Intl.DateTimeFormat('en-US', {
    timeZone: 'America/Lima', weekday: 'short', day: 'numeric', month: 'numeric',
    hour: 'numeric', minute: '2-digit', hour12: true,
  }).formatToParts(d)) p[x.type] = x.value;
  return `${DAYS[p.weekday]} ${p.day} ${MONTHS[Number(p.month) - 1]} · ` +
    `${p.hour}:${p.minute} ${p.dayPeriod.toLowerCase()}`;
}

const str = (v: unknown) => (typeof v === 'string' ? v : '');

export function buildEventMeta(id: string, e: PublicEventDoc, now: Date) {
  if (typeof e.title !== 'string' || !e.title.trim()) return null;
  const start = e.eventDate?.toDate();
  const ref = e.eventEndDate?.toDate() ?? start;
  if (ref && ref.getTime() + PAST_GRACE_MS < now.getTime()) return null;

  const c = e.costPerPlayer;
  const price = !(typeof c === 'number' && Number.isFinite(c) && c >= 0) ? '' :
    c === 0 ? 'Gratis' : `S/ ${Number.isInteger(c) ? c : c.toFixed(2)}`;
  const description = [start ? dateLine(start) : '', str(e.district) || str(e.locationAddress), price]
    .filter(Boolean).join(' · ');

  const img = e.bannerUrl?.startsWith('https://') ?
    {url: e.bannerUrl} as {url: string; width?: number; height?: number} :
    sportOgImage(e.sport, id);
  return {
    title: e.title, description, url: `${SITE}/events/${id}`,
    image: img.url, imageWidth: img.width, imageHeight: img.height,
  };
}

function metaRe(key: string): RegExp {
  return new RegExp(`<meta\\b[^>]*\\b(?:property|name)="${key}"[^>]*>`);
}

export function injectMeta(html: string, m: NonNullable<ReturnType<typeof buildEventMeta>>): string {
  const set = (h: string, attr: 'property' | 'name', key: string, value: string) =>
    h.replace(metaRe(key), () => `<meta ${attr}="${key}" content="${escapeHtml(value)}" />`);
  let out = html;
  if (m.description) out = set(out, 'name', 'description', m.description);
  out = set(out, 'property', 'og:title', m.title);
  if (m.description) out = set(out, 'property', 'og:description', m.description);
  out = set(out, 'property', 'og:url', m.url);
  out = set(out, 'property', 'og:image', m.image);
  out = set(out, 'name', 'twitter:image', m.image);
  if (m.imageWidth && m.imageHeight) {
    out = set(out, 'property', 'og:image:width', String(m.imageWidth));
    out = set(out, 'property', 'og:image:height', String(m.imageHeight));
  } else {
    out = out.replace(metaRe('og:image:width'), '').replace(metaRe('og:image:height'), '');
  }
  return out.replace(/<title>[\s\S]*?<\/title>/, () => `<title>${escapeHtml(m.title)}</title>`);
}
